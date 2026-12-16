import 'core/l10n.dart';
import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'core/backend/pinepods_backend.dart';
import 'core/backend/podcast_backend.dart';
import 'core/database/app_database.dart';
import 'core/storage/credential_store.dart';
import 'core/sync/queue_sync.dart';
import 'core/sync/playback_sync.dart';
import 'core/sync/sync_engine.dart';

class AppController extends ChangeNotifier {
  AppController(
    this.database,
    this.credentials, {
    Stream<List<ConnectivityResult>>? connectivityChanges,
    String? playbackDeviceId,
  }) : _connectivityChanges =
           connectivityChanges ?? Connectivity().onConnectivityChanged,
       _deviceIdCandidate = playbackDeviceId ?? _uuid.v4();

  final AppDatabase database;
  final CredentialStore credentials;
  final Stream<List<ConnectivityResult>> _connectivityChanges;
  final String _deviceIdCandidate;

  bool initialized = false;
  bool connected = false;
  bool demoMode = false;
  bool busy = false;
  String? error;
  String? serverUrl;
  int? userId;
  DateTime? lastSyncedAt;

  /// The server rejected the stored API key on the last refresh.
  bool authRejected = false;
  PodcastBackend? backend;
  int? Function()? activeEpisodeId;
  String? _apiKey;
  Future<void>? _refreshInFlight;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool? _wasOffline;
  Future<String>? _deviceIdFuture;
  static const _uuid = Uuid();

  Future<void> initialize() async {
    _listenForConnectivityRestoration();
    try {
      final stored = await credentials.read();
      if (stored != null) {
        serverUrl = stored.serverUrl;
        userId = stored.userId;
        _apiKey = stored.apiKey;
        backend = PinepodsBackend(
          serverUrl: stored.serverUrl,
          apiKey: stored.apiKey,
        );
        connected = true;
      }
    } catch (_) {
      // Cached content remains available even when secure storage or the
      // self-hosted server is temporarily unavailable.
    } finally {
      // Show the saved library at once; the refresh runs behind it. (It
      // used to wait on the server here: up to 15 s of splash offline.)
      initialized = true;
      notifyListeners();
    }
    // A user id that changed on the server surfaces as a 403, which the
    // refresh resolves itself.
    if (connected && !demoMode) unawaited(refresh(silent: true));
  }

  Future<void> connect(String rawServerUrl, String apiKey) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final normalized = _normalizeUrl(rawServerUrl);
      final candidate = PinepodsBackend(
        serverUrl: normalized,
        apiKey: apiKey.trim(),
      );
      final verifiedUserId = await candidate.verifyConnection();
      // Another server or account: the cached library, queue and unsent
      // changes belong to the old one and would be sent to the new one.
      final previous = await credentials.read();
      if (previous != null &&
          (previous.serverUrl != normalized ||
              previous.userId != verifiedUserId)) {
        await database.clearAll();
      }
      await credentials.write(
        StoredSession(
          serverUrl: normalized,
          apiKey: apiKey.trim(),
          userId: verifiedUserId,
        ),
      );
      backend = candidate;
      _apiKey = apiKey.trim();
      serverUrl = normalized;
      userId = verifiedUserId;
      connected = true;
      demoMode = false;
      await refresh(silent: true);
    } catch (exception) {
      error = exception.toString();
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Replaces a rejected (or rotated) API key for the same server, keeping
  /// the library and every unsent change, then sends them.
  Future<void> updateApiKey(String apiKey) async {
    final server = serverUrl;
    if (server == null || demoMode) return;
    await connect(server, apiKey);
    await refresh(silent: true, forceMutationRetry: true);
  }

  Future<void> enterDemo() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await database.seedDemo();
      demoMode = true;
      connected = true;
      serverUrl = appStrings.demoLibrary;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Pull-to-refresh and retry buttons. A failure is shown through [error];
  /// it is not rethrown, so it doesn't reach the zone handler and Sentry.
  Future<void> refreshFromUser() async {
    try {
      await refresh();
    } catch (_) {}
  }

  Future<void> refresh({
    bool silent = false,
    bool forceMutationRetry = false,
  }) async {
    final current = _refreshInFlight;
    if (current != null) {
      await current;
      return;
    }
    final operation = _performRefresh(
      silent: silent,
      forceMutationRetry: forceMutationRetry,
    );
    _refreshInFlight = operation;
    try {
      await operation;
    } finally {
      if (identical(_refreshInFlight, operation)) _refreshInFlight = null;
    }
  }

  Future<void> _performRefresh({
    required bool silent,
    required bool forceMutationRetry,
  }) async {
    if (backend == null || userId == null) return;
    if (!silent) {
      busy = true;
      error = null;
      notifyListeners();
    }
    try {
      await SyncEngine(
        database,
        backend!,
        userId!,
      ).refresh(forceMutationRetry: forceMutationRetry);
      lastSyncedAt = DateTime.now();
      authRejected = false;
      // Clears "Offline — showing saved library" after a silent refresh too.
      error = null;
    } catch (exception) {
      if (exception is SyncAuthRejectedException ||
          (exception is PinepodsException && exception.statusCode == 401)) {
        authRejected = true;
        error = appStrings.apiKeyRejectedKeptChanges;
        if (!silent) rethrow;
        return;
      }
      if (exception is PinepodsException && exception.statusCode == 403) {
        try {
          await _resolveUserIdentity();
          await SyncEngine(
            database,
            backend!,
            userId!,
          ).refresh(forceMutationRetry: forceMutationRetry);
          lastSyncedAt = DateTime.now();
          error = null;
          return;
        } catch (_) {
          // Fall through to the cached-library state below.
        }
      }
      error = appStrings.offlineSavedLibrary;
      if (!silent) rethrow;
    } finally {
      if (!silent) busy = false;
      notifyListeners();
    }
  }

  Future<List<RemotePodcast>> searchCachedPodcasts(String query) async {
    final rows = await database.searchDiscoveryCache(query);
    return rows
        .map((row) {
          try {
            return RemotePodcast.fromJson(
              (jsonDecode(row.podcastJson) as Map).cast<String, Object?>(),
            );
          } catch (_) {
            return null;
          }
        })
        .whereType<RemotePodcast>()
        .toList(growable: false);
  }

  Future<List<RemotePodcast>> searchPodcasts(
    String query, {
    String provider = 'podcast_index',
  }) async {
    final currentBackend = backend;
    if (currentBackend == null || userId == null) {
      return searchCachedPodcasts(query);
    }
    final results = await currentBackend.searchPodcasts(
      query,
      provider: provider,
    );
    await Future.wait(results.map(_cachePodcast));
    error = null;
    notifyListeners();
    return results;
  }

  Future<PodcastDetailBundle> cachedPodcastDetails(RemotePodcast seed) async {
    var podcast = seed;
    var cachedEpisodes = const <RemoteEpisode>[];
    final cached = await database.discoveryCache(seed.feedUrl);
    if (cached != null) {
      try {
        podcast = RemotePodcast.fromJson(
          (jsonDecode(cached.podcastJson) as Map).cast<String, Object?>(),
        );
        cachedEpisodes = (jsonDecode(cached.episodesJson) as List)
            .whereType<Map>()
            .map((json) => RemoteEpisode.fromJson(json.cast<String, Object?>()))
            .toList(growable: false);
      } catch (_) {
        podcast = seed;
        cachedEpisodes = const [];
      }
    }
    final localPodcast = await _localPodcast(seed);
    if (localPodcast == null) {
      return PodcastDetailBundle(
        podcast: podcast,
        episodes: cachedEpisodes,
        subscribed: false,
      );
    }
    final records = await database.podcastEpisodes(localPodcast.id);
    final localById = {for (final episode in records) episode.id: episode};
    return PodcastDetailBundle(
      podcast: _remotePodcast(localPodcast, fallback: podcast),
      episodes: _mergeSavedEpisodes(cachedEpisodes, records),
      subscribed: true,
      localEpisodes: localById,
    );
  }

  Future<PodcastDetailBundle> refreshPodcastDetails(RemotePodcast seed) async {
    final currentBackend = backend;
    final currentUserId = userId;
    if (currentBackend == null || currentUserId == null) {
      return cachedPodcastDetails(seed);
    }
    final localPodcast = await _localPodcast(seed);
    final subscribed = localPodcast != null;
    final requestPodcast = localPodcast == null
        ? seed
        : _remotePodcast(localPodcast, fallback: seed);
    final details = await currentBackend.getPodcastDetails(
      currentUserId,
      requestPodcast,
      subscribed: subscribed,
    );
    final episodes = await currentBackend.getPodcastEpisodes(
      currentUserId,
      details,
      subscribed: subscribed,
    );
    await _cachePodcast(details, episodes: episodes);
    if (localPodcast != null) {
      final existingEpisodes = await database.podcastEpisodes(localPodcast.id);
      final existingById = {
        for (final episode in existingEpisodes) episode.id: episode,
      };
      await database.upsertPodcast(
        _podcastCompanion(details.copyWith(id: localPodcast.id)),
      );
      await database.upsertEpisodes(
        episodes.map(
          (episode) => _episodeCompanion(
            episode,
            podcastId: localPodcast.id,
            podcastTitle: details.title,
            existing: existingById[episode.id],
          ),
        ),
      );
    }
    final refreshedLocalEpisodes = localPodcast == null
        ? const <EpisodeRecord>[]
        : await database.podcastEpisodes(localPodcast.id);
    return PodcastDetailBundle(
      podcast: details.copyWith(id: localPodcast?.id ?? details.id),
      episodes: localPodcast == null
          ? episodes
          : _mergeSavedEpisodes(episodes, refreshedLocalEpisodes),
      subscribed: subscribed,
      localEpisodes: {
        for (final episode in refreshedLocalEpisodes) episode.id: episode,
      },
    );
  }

  /// Library podcasts without a feed URL can only be matched by local id.
  Future<PodcastRecord?> _localPodcast(RemotePodcast podcast) async {
    if (podcast.feedUrl.trim().isNotEmpty) {
      return database.podcastByFeedUrl(podcast.feedUrl);
    }
    return database.podcastById(podcast.id);
  }

  Future<bool> isSubscribed(String feedUrl) async =>
      await database.podcastByFeedUrl(feedUrl) != null;

  Future<void> subscribe(RemotePodcast podcast) async {
    final currentBackend = backend;
    final currentUserId = userId;
    if (currentBackend == null || currentUserId == null) {
      throw PinepodsException(appStrings.connectToSubscribe);
    }
    final temporary = podcast.copyWith(
      id: _temporaryPodcastId(podcast.feedUrl),
    );
    await _cachePodcast(temporary);
    await database.upsertPodcast(_podcastCompanion(temporary));
    notifyListeners();
    try {
      final remoteId = await currentBackend.subscribe(currentUserId, podcast);
      if (remoteId > 0) {
        await database.reconcilePodcastId(
          temporaryId: temporary.id,
          podcast: _podcastCompanion(podcast.copyWith(id: remoteId)),
        );
      }
      error = null;
      unawaited(refresh(silent: true));
    } catch (_) {
      await _enqueueMutation('podcast_subscribe', null, temporary.toJson());
      error = appStrings.subscriptionSavedOffline;
    }
    notifyListeners();
  }

  Future<void> unsubscribe(RemotePodcast podcast) async {
    final local = await _localPodcast(podcast);
    final saved = local == null
        ? podcast
        : _remotePodcast(local, fallback: podcast);
    await _cachePodcast(saved);
    await database.removePodcastByFeedUrl(saved.feedUrl);
    notifyListeners();
    if (backend == null || userId == null) {
      await _enqueueMutation('podcast_unsubscribe', null, saved.toJson());
      error = appStrings.unsubscriptionSavedOffline;
      notifyListeners();
      return;
    }
    try {
      await backend!.unsubscribe(userId!, saved);
      error = null;
      unawaited(refresh(silent: true));
    } catch (_) {
      await _enqueueMutation('podcast_unsubscribe', null, saved.toJson());
      error = appStrings.unsubscriptionSavedOffline;
    }
    notifyListeners();
  }

  Future<void> setCompleted(EpisodeRecord episode, bool completed) async {
    // A played episode leaves Up next (the player keeps the one playing).
    if (completed && (await database.queueEpisodeIds()).contains(episode.id)) {
      unawaited(removeFromQueue(episode));
    }
    final event = await _setCompletedLocally(episode, completed);
    if (backend != null && userId != null && episode.id > 0) {
      try {
        await _sendPlaybackEvent(event);
        await database.supersedeMutations(episode.id, const {
          'completed',
          'position',
        });
      } catch (_) {
        await _queueCompleted(event);
        error = appStrings.savedOfflineWillSync;
        notifyListeners();
      }
    }
  }

  /// Marks many episodes played with one request where the server has a
  /// bulk endpoint; unplayed (which has none) goes one by one.
  Future<void> setCompletedMany(
    Iterable<EpisodeRecord> episodes,
    bool completed,
  ) async {
    final list = episodes.toList();
    if (!completed || list.length < 2) {
      for (final episode in list) {
        await setCompleted(episode, completed);
      }
      return;
    }
    final queued = (await database.queueEpisodeIds()).toSet();
    final events = [
      for (final episode in list) await _setCompletedLocally(episode, true),
    ];
    final leaving = list.where((episode) => queued.contains(episode.id));
    if (leaving.isNotEmpty) unawaited(removeManyFromQueue(leaving));
    final remote = events.where((event) => event.episodeId > 0).toList();
    final currentBackend = backend;
    if (remote.isEmpty || currentBackend == null || userId == null) return;
    try {
      if (currentBackend is! BulkEpisodeBackend) {
        throw UnsupportedError('No bulk endpoint');
      }
      await (currentBackend as BulkEpisodeBackend).markCompletedMany(userId!, [
        for (final event in remote) event.episodeId,
      ]);
      for (final event in remote) {
        await database.supersedeMutations(event.episodeId, const {
          'completed',
          'position',
        });
      }
    } catch (_) {
      // Each change is kept and sent on its own later.
      for (final event in remote) {
        await _queueCompleted(event);
      }
      flushOutboxSoon();
    }
  }

  Future<void> _queueCompleted(PlaybackSyncEvent event) => _enqueueMutation(
    'completed',
    event.episodeId,
    {...event.toPayload(), 'value': event.completed},
  );

  /// Sends queued changes in the background (failures stay queued).
  void flushOutboxSoon() {
    final currentBackend = backend;
    final currentUserId = userId;
    if (currentBackend == null || currentUserId == null) return;
    unawaited(
      SyncEngine(
        database,
        currentBackend,
        currentUserId,
      ).flushPendingMutations(ignoreBackoff: true).catchError((_) {}),
    );
  }

  Future<PlaybackSyncEvent> _setCompletedLocally(
    EpisodeRecord episode,
    bool completed,
  ) async {
    final occurredAt = DateTime.now().toUtc();
    final deviceId = await _playbackDeviceId();
    final event = PlaybackSyncEvent(
      episodeId: episode.id,
      positionSeconds: completed && episode.durationSeconds > 0
          ? episode.durationSeconds
          : episode.positionSeconds,
      durationSeconds: episode.durationSeconds,
      completed: completed,
      kind: completed
          ? PlaybackEventKind.completed
          : PlaybackEventKind.uncompleted,
      occurredAt: occurredAt,
      deviceId: deviceId,
      mediaIdentity: episode.audioUrl.trim(),
    );
    await database.setCompleted(
      episode.id,
      completed,
      playbackUpdatedAt: occurredAt,
      deviceId: deviceId,
      mediaIdentity: event.mediaIdentity,
      // Undoing "played" (or marking unplayed) keeps where the listener was.
      restorePosition: !completed && episode.positionSeconds > 0
          ? Duration(seconds: episode.positionSeconds)
          : null,
    );
    return event;
  }

  Future<void> recordPosition(
    EpisodeRecord episode,
    Duration position, {
    bool userInitiatedSeek = false,
    bool periodic = false,
  }) async {
    if (kDebugMode) {
      debugPrint(
        '[PodpinePlayback][persistence] recordPosition id=${episode.id} '
        'position=${position.inSeconds}s seek=$userInitiatedSeek',
      );
    }
    final occurredAt = DateTime.now().toUtc();
    final deviceId = await _playbackDeviceId();
    final event = PlaybackSyncEvent(
      episodeId: episode.id,
      positionSeconds: position.inSeconds,
      durationSeconds: episode.durationSeconds,
      completed: false,
      kind: userInitiatedSeek
          ? PlaybackEventKind.seek
          : PlaybackEventKind.progress,
      occurredAt: occurredAt,
      deviceId: deviceId,
      mediaIdentity: episode.audioUrl.trim(),
    );
    await database.setPosition(
      episode.id,
      position,
      playbackUpdatedAt: occurredAt,
      deviceId: deviceId,
      userInitiatedSeek: userInitiatedSeek,
      mediaIdentity: event.mediaIdentity,
    );
    if (backend != null && userId != null && episode.id > 0) {
      final now = DateTime.now();
      final lastSent = _lastPositionSendAt[episode.id];
      if (periodic &&
          !userInitiatedSeek &&
          lastSent != null &&
          now.difference(lastSent) < positionUploadInterval) {
        // A routine save during playback. Sending each one kept the radio
        // awake the whole time an episode played; it waits in the outbox
        // instead, and the next send replaces it.
        await _enqueueMutation('position', episode.id, event.toPayload());
        return;
      }
      _lastPositionSendAt[episode.id] = now;
      // Saved locally above; the server copy follows without holding up
      // play, pause or a seek. Sends go one at a time, in order, so a slow
      // failure cannot queue an older position after a newer one landed.
      final send = _positionSends.then((_) async {
        try {
          await _sendPlaybackEvent(event);
          await database.acknowledgePlaybackEvent(event);
          await database.supersedeMutations(episode.id, const {'position'});
        } catch (_) {
          await _enqueueMutation('position', episode.id, event.toPayload());
        }
      });
      _positionSends = send.catchError((_) {});
    }
  }

  Future<void> _positionSends = Future<void>.value();

  /// How often routine saves during playback reach the server. Pauses,
  /// seeks, episode changes and leaving the app still send at once.
  static const positionUploadInterval = Duration(seconds: 60);
  final Map<int, DateTime> _lastPositionSendAt = <int, DateTime>{};

  /// Completes when every position sent so far has reached the server or
  /// the outbox.
  @visibleForTesting
  Future<void> get positionSendsSettled => _positionSends;

  /// Whether the Playlists section has anything to show.
  bool get supportsPlaylists => demoMode || backend is PlaylistBackend;

  /// Server playlists, or demo playlists built from the demo episodes.
  Future<List<RemotePlaylist>> playlists() async {
    if (demoMode) {
      final episodes = await database.allEpisodes();
      return [
        for (final (playlist, rule) in _demoPlaylists)
          RemotePlaylist(
            id: playlist.id,
            name: playlist.name,
            description: playlist.description,
            isSystem: true,
            episodeCount: episodes.where(rule).length,
          ),
      ];
    }
    final currentBackend = backend;
    final currentUserId = userId;
    if (currentBackend is! PlaylistBackend || currentUserId == null) {
      return const <RemotePlaylist>[];
    }
    return (currentBackend as PlaylistBackend).getPlaylists(currentUserId);
  }

  /// Ids of a playlist's episodes, in order. Episodes from podcasts this
  /// device knows are cached locally first, so they play, download and sync
  /// like any other episode; others are left out.
  Future<List<int>> playlistEpisodeIds(RemotePlaylist playlist) async {
    if (demoMode) {
      final rule = _demoPlaylists
          .firstWhere((entry) => entry.$1.id == playlist.id)
          .$2;
      final episodes = (await database.allEpisodes()).where(rule).toList()
        ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
      return [for (final episode in episodes) episode.id];
    }
    final currentBackend = backend;
    final currentUserId = userId;
    if (currentBackend is! PlaylistBackend || currentUserId == null) {
      return const <int>[];
    }
    final remote = await (currentBackend as PlaylistBackend)
        .getPlaylistEpisodes(currentUserId, playlist.id);
    final podcasts = {
      for (final podcast in await database.watchPodcasts().first)
        podcast.id: podcast,
    };
    final existing = {
      for (final episode in await database.allEpisodes()) episode.id: episode,
    };
    final cacheable = remote
        .where((episode) => podcasts.containsKey(episode.podcastId))
        .toList(growable: false);
    await database.upsertEpisodes(
      cacheable.map(
        (episode) => _episodeCompanion(
          episode,
          podcastId: episode.podcastId,
          podcastTitle: podcasts[episode.podcastId]!.title,
          existing: existing[episode.id],
        ),
      ),
    );
    return [for (final episode in cacheable) episode.id];
  }

  static final _demoPlaylists =
      <(RemotePlaylist, bool Function(EpisodeRecord))>[
        (
          const RemotePlaylist(
            id: -1,
            name: 'Fresh releases',
            description: 'Everything you have not played, newest first.',
          ),
          (episode) => !episode.completed,
        ),
        (
          const RemotePlaylist(
            id: -2,
            name: 'Quick listens',
            description: 'Unplayed episodes of 45 minutes or less.',
          ),
          (episode) =>
              !episode.completed &&
              episode.durationSeconds > 0 &&
              episode.durationSeconds <= 45 * 60,
        ),
        (
          const RemotePlaylist(
            id: -3,
            name: 'Almost done',
            description: 'Episodes you have started and not finished.',
          ),
          (episode) => !episode.completed && episode.positionSeconds > 0,
        ),
      ];

  Future<String> loadChapters(EpisodeRecord episode) async {
    if (episode.chaptersJson != '[]' ||
        backend == null ||
        userId == null ||
        episode.id <= 0) {
      return episode.chaptersJson;
    }
    try {
      final chapters = await backend!.getChapters(userId!, episode.id);
      if (chapters != '[]') {
        await database.setEpisodeChapters(episode.id, chapters);
      }
      return chapters;
    } catch (_) {
      return episode.chaptersJson;
    }
  }

  Future<void> addToQueue(EpisodeRecord episode, {bool next = false}) async {
    final baseOrder = await database.queueEpisodeIds();
    final afterEpisodeId = next ? activeEpisodeId?.call() : null;
    // "Play next" with nothing playing goes to the front, not the end.
    await database.addToQueue(
      episode.id,
      afterEpisodeId: afterEpisodeId,
      front: next && afterEpisodeId == null,
    );
    final order = await database.queueEpisodeIds();
    if (episode.id <= 0) return;
    await _submitQueueOperation(
      type: 'queue_add',
      episodeId: episode.id,
      baseOrder: baseOrder,
      desiredOrder: order,
      offlineMessage: appStrings.queueChangedOffline,
    );
  }

  Future<void> removeFromQueue(EpisodeRecord episode) async {
    final baseOrder = await database.queueEpisodeIds();
    await database.removeFromQueue(episode.id);
    if (episode.id <= 0) return;
    await _submitQueueOperation(
      type: 'queue_remove',
      episodeId: episode.id,
      baseOrder: baseOrder,
      desiredOrder: await database.queueEpisodeIds(),
      offlineMessage: appStrings.queueChangedOffline,
    );
  }

  /// Adds many episodes, in order, as one queue change.
  Future<void> addManyToQueue(Iterable<EpisodeRecord> episodes) async {
    final baseOrder = await database.queueEpisodeIds();
    final adding = episodes
        .where((episode) => !baseOrder.contains(episode.id))
        .toList();
    if (adding.isEmpty) return;
    for (final episode in adding) {
      await database.addToQueue(episode.id);
    }
    await _submitQueueChange(baseOrder, appStrings.queueChangedOffline);
  }

  /// Removes many episodes as one queue change.
  Future<void> removeManyFromQueue(Iterable<EpisodeRecord> episodes) async {
    final baseOrder = await database.queueEpisodeIds();
    final removing = episodes
        .where((episode) => baseOrder.contains(episode.id))
        .toList();
    if (removing.isEmpty) return;
    for (final episode in removing) {
      await database.removeFromQueue(episode.id);
    }
    await _submitQueueChange(baseOrder, appStrings.queueChangedOffline);
  }

  /// Sends the local queue as the target order: the sync adds and removes
  /// what differs (adds in one bulk request) and reorders once.
  Future<void> _submitQueueChange(
    List<int> baseOrder,
    String offlineMessage,
  ) async {
    final desiredOrder = await database.queueEpisodeIds();
    if (![...baseOrder, ...desiredOrder].any((id) => id > 0)) return;
    await _submitQueueOperation(
      type: 'queue_reorder',
      baseOrder: baseOrder,
      desiredOrder: desiredOrder,
      offlineMessage: offlineMessage,
    );
  }

  Future<void> reorderQueue(List<EpisodeRecord> episodes) async {
    final baseOrder = await database.queueEpisodeIds();
    final order = episodes.map((episode) => episode.id).toList(growable: false);
    await database.reorderQueue(order);
    final desiredOrder = await database.queueEpisodeIds();
    if (!desiredOrder.any((id) => id > 0)) return;
    await _submitQueueOperation(
      type: 'queue_reorder',
      baseOrder: baseOrder,
      desiredOrder: desiredOrder,
      offlineMessage: appStrings.queueOrderSavedOffline,
    );
  }

  /// Moves a queued episode to the top, so the one playing leads Up next.
  /// Episodes not in the queue are left out of it.
  Future<void> moveToFrontOfQueue(int episodeId) async {
    final order = await database.queueEpisodeIds();
    if (order.isEmpty || order.first == episodeId) return;
    if (!order.contains(episodeId)) return;
    final desired = [episodeId, ...order.where((id) => id != episodeId)];
    await database.reorderQueue(desired);
    if (!desired.any((id) => id > 0)) return;
    // Playback starts from the local order; the server catches up behind it
    // rather than holding up the audio for a round trip (or a timeout).
    unawaited(
      _submitQueueOperation(
        type: 'queue_reorder',
        baseOrder: order,
        desiredOrder: desired,
        offlineMessage: appStrings.queueOrderSavedOffline,
      ),
    );
  }

  Future<void> clearQueue() async {
    final removedIds = await database.queueEpisodeIds();
    if (removedIds.isEmpty) return;
    await database.clearQueue();
    if (!removedIds.any((id) => id > 0)) return;
    await _submitQueueOperation(
      type: 'queue_clear',
      baseOrder: removedIds,
      desiredOrder: const [],
      offlineMessage: appStrings.queueClearSavedOffline,
    );
  }

  Future<void> _submitQueueOperation({
    required String type,
    required List<int> baseOrder,
    required List<int> desiredOrder,
    required String offlineMessage,
    int? episodeId,
  }) async {
    final baseRevision =
        await database.acknowledgedQueueRevision() ?? queueRevision(baseOrder);
    final operationId = await _enqueueMutation(type, episodeId, {
      'baseRevision': baseRevision,
      'baseOrder': baseOrder,
      'order': desiredOrder,
    });
    final currentBackend = backend;
    final currentUserId = userId;
    if (currentBackend == null || currentUserId == null) return;

    await SyncEngine(
      database,
      currentBackend,
      currentUserId,
    ).flushPendingMutations(ignoreBackoff: true);
    if (await database.mutationById(operationId) != null) {
      error = offlineMessage;
    } else {
      error = null;
    }
    notifyListeners();
  }

  Future<bool> removeFromInbox(
    EpisodeRecord episode, {
    bool? markAsPlayed,
  }) async {
    final shouldMarkAsPlayed =
        markAsPlayed ??
        (await database.inboxSwipePreferences()).markRemovedAsPlayed;
    await database.removeFromInbox(episode.id);
    if (episode.completed || !shouldMarkAsPlayed) return false;
    await setCompleted(episode, true);
    return true;
  }

  Future<void> restoreToInbox(
    EpisodeRecord episode, {
    bool restoreAsUnplayed = false,
  }) async {
    await database.restoreToInbox(episode.id);
    if (restoreAsUnplayed) await setCompleted(episode, false);
  }

  /// Records that the episode's audio is (or is no longer) on this device.
  /// Local only: Pinepods' "downloaded" endpoints make the *server* download
  /// or delete its own copy, which a phone download must never do.
  Future<void> setDownloaded(EpisodeRecord episode, bool downloaded) =>
      database.setDownloaded(episode.id, downloaded);

  Future<void> disconnect() async {
    await credentials.clear();
    await database.clearAll();
    connected = false;
    demoMode = false;
    serverUrl = null;
    userId = null;
    backend = null;
    _apiKey = null;
    lastSyncedAt = null;
    notifyListeners();
  }

  void _listenForConnectivityRestoration() {
    if (_connectivitySubscription != null) return;
    _connectivitySubscription = _connectivityChanges.listen((results) {
      final offline =
          results.isEmpty ||
          results.every((result) => result == ConnectivityResult.none);
      final restored = _wasOffline == true && !offline;
      _wasOffline = offline;
      if (restored && backend != null && userId != null) {
        unawaited(refresh(silent: true, forceMutationRetry: true));
      }
    });
  }

  @override
  void dispose() {
    unawaited(_connectivitySubscription?.cancel());
    super.dispose();
  }

  Future<void> _resolveUserIdentity() async {
    final currentBackend = backend;
    if (currentBackend == null) return;
    final resolvedUserId = await currentBackend.verifyConnection();
    if (resolvedUserId == userId) return;
    userId = resolvedUserId;
    if (serverUrl != null && _apiKey != null) {
      await credentials.write(
        StoredSession(
          serverUrl: serverUrl!,
          apiKey: _apiKey!,
          userId: resolvedUserId,
        ),
      );
    }
  }

  Future<String> _enqueueMutation(
    String type,
    int? episodeId,
    Map<String, Object?> payload,
  ) async {
    final id = _uuid.v4();
    final encodedPayload = Map<String, Object?>.of(payload);
    if (type.startsWith('queue_')) encodedPayload['operationId'] = id;
    await database.enqueueMutation(
      SyncMutationsCompanion.insert(
        id: id,
        type: type,
        episodeId: Value(episodeId),
        payload: Value(jsonEncode(encodedPayload)),
        createdAt: DateTime.now().toUtc(),
      ),
    );
    return id;
  }

  Future<String> _playbackDeviceId() =>
      _deviceIdFuture ??= database.ensureSyncDeviceId(_deviceIdCandidate);

  Future<void> _sendPlaybackEvent(PlaybackSyncEvent event) {
    final currentBackend = backend!;
    final currentUserId = userId!;
    if (currentBackend is PlaybackEventBackend) {
      return (currentBackend as PlaybackEventBackend).updatePlaybackEvent(
        currentUserId,
        event,
      );
    }
    return switch (event.kind) {
      PlaybackEventKind.completed ||
      PlaybackEventKind.uncompleted => currentBackend.markCompleted(
        currentUserId,
        event.episodeId,
        event.completed,
      ),
      PlaybackEventKind.progress ||
      PlaybackEventKind.seek => currentBackend.updatePlayback(
        currentUserId,
        event.episodeId,
        Duration(seconds: event.positionSeconds),
      ),
    };
  }

  Future<void> _cachePodcast(
    RemotePodcast podcast, {
    List<RemoteEpisode>? episodes,
  }) => database.cacheDiscovery(
    feedUrl: podcast.feedUrl,
    title: podcast.title,
    podcastJson: jsonEncode(podcast.toJson()),
    episodesJson: episodes == null
        ? null
        : jsonEncode(episodes.map((episode) => episode.toJson()).toList()),
  );

  static PodcastRowsCompanion _podcastCompanion(RemotePodcast podcast) =>
      PodcastRowsCompanion.insert(
        id: Value(podcast.id),
        title: podcast.title,
        author: Value(podcast.author),
        artworkUrl: Value(podcast.artworkUrl),
        description: Value(podcast.description),
        feedUrl: Value(podcast.feedUrl),
        episodeCount: Value(podcast.episodeCount),
        websiteUrl: Value(podcast.websiteUrl),
        categoriesJson: Value(jsonEncode(podcast.categories)),
        explicit: Value(podcast.explicit),
        podcastIndexId: Value(podcast.podcastIndexId),
      );

  static RemotePodcast _remotePodcast(
    PodcastRecord record, {
    RemotePodcast? fallback,
  }) => RemotePodcast(
    id: record.id,
    title: record.title,
    author: record.author.isEmpty ? fallback?.author ?? '' : record.author,
    artworkUrl: record.artworkUrl.isEmpty
        ? fallback?.artworkUrl ?? ''
        : record.artworkUrl,
    description: record.description.isEmpty
        ? fallback?.description ?? ''
        : record.description,
    feedUrl: record.feedUrl.isEmpty ? fallback?.feedUrl ?? '' : record.feedUrl,
    episodeCount: record.episodeCount == 0
        ? fallback?.episodeCount ?? 0
        : record.episodeCount,
    websiteUrl: record.websiteUrl.isEmpty
        ? fallback?.websiteUrl ?? ''
        : record.websiteUrl,
    categories: _decodeCategories(record.categoriesJson).isEmpty
        ? fallback?.categories ?? const []
        : _decodeCategories(record.categoriesJson),
    explicit: record.explicit || (fallback?.explicit ?? false),
    podcastIndexId: record.podcastIndexId == 0
        ? fallback?.podcastIndexId ?? 0
        : record.podcastIndexId,
  );

  static EpisodeRowsCompanion _episodeCompanion(
    RemoteEpisode episode, {
    required int podcastId,
    required String podcastTitle,
    EpisodeRecord? existing,
  }) => EpisodeRowsCompanion.insert(
    id: Value(episode.id),
    podcastId: podcastId,
    podcastTitle: episode.podcastTitle.trim().isEmpty
        ? existing?.podcastTitle ?? podcastTitle
        : episode.podcastTitle,
    title: episode.title.trim().isEmpty
        ? existing?.title ?? 'Untitled episode'
        : episode.title,
    description: Value(
      episode.description.trim().isEmpty
          ? existing?.description ?? ''
          : episode.description,
    ),
    artworkUrl: Value(
      episode.artworkUrl.trim().isEmpty
          ? existing?.artworkUrl ?? ''
          : episode.artworkUrl,
    ),
    audioUrl: Value(
      episode.audioUrl.trim().isEmpty
          ? existing?.audioUrl ?? ''
          : episode.audioUrl,
    ),
    publishedAt: episode.publishedAt.year <= 1971
        ? existing?.publishedAt ?? episode.publishedAt
        : episode.publishedAt,
    durationSeconds: Value(
      episode.durationSeconds == 0
          ? existing?.durationSeconds ?? 0
          : episode.durationSeconds,
    ),
    positionSeconds: Value(
      existing?.positionSeconds ?? episode.positionSeconds,
    ),
    completed: Value(existing?.completed ?? episode.completed),
    queued: Value(existing?.queued ?? episode.queued),
    downloaded: Value(existing?.downloaded ?? false),
    isYoutube: Value(existing?.isYoutube ?? episode.isYoutube),
    chaptersJson: Value(
      episode.chaptersJson == '[]'
          ? existing?.chaptersJson ?? '[]'
          : episode.chaptersJson,
    ),
    updatedAt: DateTime.now().toUtc(),
  );

  static RemoteEpisode _remoteEpisode(
    EpisodeRecord episode, {
    RemoteEpisode? fallback,
  }) => RemoteEpisode(
    id: episode.id,
    podcastId: episode.podcastId,
    podcastTitle: episode.podcastTitle.isEmpty
        ? fallback?.podcastTitle ?? ''
        : episode.podcastTitle,
    title: episode.title.isEmpty
        ? fallback?.title ?? 'Untitled episode'
        : episode.title,
    description: episode.description.isEmpty
        ? fallback?.description ?? ''
        : episode.description,
    artworkUrl: episode.artworkUrl.isEmpty
        ? fallback?.artworkUrl ?? ''
        : episode.artworkUrl,
    audioUrl: episode.audioUrl.isEmpty
        ? fallback?.audioUrl ?? ''
        : episode.audioUrl,
    publishedAt: episode.publishedAt.year <= 1971
        ? fallback?.publishedAt ?? episode.publishedAt
        : episode.publishedAt,
    durationSeconds: episode.durationSeconds == 0
        ? fallback?.durationSeconds ?? 0
        : episode.durationSeconds,
    positionSeconds: episode.positionSeconds,
    completed: episode.completed,
    queued: episode.queued,
    downloaded: episode.downloaded,
    isYoutube: episode.isYoutube || (fallback?.isYoutube ?? false),
    chaptersJson: episode.chaptersJson == '[]'
        ? fallback?.chaptersJson ?? '[]'
        : episode.chaptersJson,
  );

  static List<RemoteEpisode> _mergeSavedEpisodes(
    List<RemoteEpisode> cached,
    List<EpisodeRecord> local,
  ) {
    final cachedById = {for (final episode in cached) episode.id: episode};
    final localIds = local.map((episode) => episode.id).toSet();
    final merged = [
      for (final episode in local)
        _remoteEpisode(episode, fallback: cachedById[episode.id]),
      for (final episode in cached)
        if (!localIds.contains(episode.id)) episode,
    ];
    merged.sort((left, right) => right.publishedAt.compareTo(left.publishedAt));
    return merged;
  }

  static List<String> _decodeCategories(String json) {
    try {
      return (jsonDecode(json) as List)
          .map((category) => '$category')
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static int _temporaryPodcastId(String feedUrl) {
    var hash = 0x811c9dc5;
    for (final unit in feedUrl.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return -(hash == 0 ? 1 : hash);
  }

  static String _normalizeUrl(String input) {
    var value = input.trim();
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'https://$value';
    }
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasAuthority) {
      throw PinepodsException(appStrings.enterValidServerUrl);
    }
    return value.replaceFirst(RegExp(r'/+$'), '');
  }
}

class PodcastDetailBundle {
  const PodcastDetailBundle({
    required this.podcast,
    required this.episodes,
    required this.subscribed,
    this.localEpisodes = const {},
  });

  final RemotePodcast podcast;
  final List<RemoteEpisode> episodes;
  final bool subscribed;
  final Map<int, EpisodeRecord> localEpisodes;
}
