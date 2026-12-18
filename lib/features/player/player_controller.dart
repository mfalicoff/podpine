import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/database/app_database.dart';
import '../../core/l10n.dart';
import 'audio_level_scanner.dart';
import 'notification_permission.dart';
import 'playback_options.dart';
import 'podpine_audio_handler.dart';
import 'silence_map.dart';

/// UI-facing playback state. The platform-capable [AudioHandler] owns audio;
/// this controller maps its streams and commands onto Podpine's episode model.
class PlayerController extends ChangeNotifier with WidgetsBindingObserver {
  PlayerController(
    this.database,
    this._handler,
    this._recordPosition,
    this._setCompleted, {
    Future<String> Function(EpisodeRecord episode)? chapterLoader,
    this.recordSeek,
    this.moveToFrontOfQueue,
    this.recordProgress,
    this.powerSavingAudio = false,
    this.levelScanner = const DeviceAudioLevelScanner(),
    this.silenceDetector = const SilenceDetector(),
  }) : _loadChapters = chapterLoader {
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _playbackSubscription = _handler.playbackState.listen(_onPlaybackState);
    _mediaItemSubscription = _handler.mediaItem.listen(_onMediaItem);
    _customEventSubscription = _handler.customEvent.listen(_onCustomEvent);
    _updateTicker();
    _settingsReady = _loadSettings().then((_) => _restoreLastPlayed());
  }

  final AppDatabase database;
  final AudioHandler _handler;
  final Future<void> Function(EpisodeRecord episode, Duration position)
  _recordPosition;
  final Future<void> Function(EpisodeRecord episode, bool completed)
  _setCompleted;
  final Future<void> Function(EpisodeRecord episode, Duration position)?
  recordSeek;

  /// Saves a routine position taken during playback. It can be sent to the
  /// server less often than [_recordPosition]; defaults to it.
  final Future<void> Function(EpisodeRecord episode, Duration position)?
  recordProgress;

  /// Puts a queued episode at the top of Up next when it starts.
  final Future<void> Function(int episodeId)? moveToFrontOfQueue;
  final Future<String> Function(EpisodeRecord episode)? _loadChapters;
  final Map<int, EpisodeRecord> _episodesById = <int, EpisodeRecord>{};
  final Set<String> _handledCompletionEvents = <String>{};
  final Set<int> _completedEpisodeIds = <int>{};

  StreamSubscription<PlaybackState>? _playbackSubscription;
  StreamSubscription<MediaItem?>? _mediaItemSubscription;
  StreamSubscription<dynamic>? _customEventSubscription;

  /// Whether the player was built with power-saving audio (Android
  /// offload), which stops its own silence detector on offloaded audio.
  final bool powerSavingAudio;
  final AudioLevelScanner levelScanner;
  final SilenceDetector silenceDetector;

  /// How the handler last said it skips silences in the current item.
  String _silenceMode = SilenceMode.off;
  String? _silenceError;

  /// Episodes whose silence map the handler has.
  final Set<int> _silenceMapsSent = <int>{};
  final Set<int> _silenceScanning = <int>{};
  final Set<int> _silenceScanFailed = <int>{};

  /// Scans run one at a time.
  Future<void> _scanChain = Future<void>.value();
  Timer? _timer;
  Duration? _tickEvery;
  bool _foreground = true;
  bool _disposed = false;
  late final Future<void> _settingsReady;
  PlaybackState _playbackState = PlaybackState();
  List<int> _playbackQueueIds = const <int>[];
  List<String> _playbackQueueAudioUrls = const <String>[];
  Map<int, String> _completedDownloadPaths = const <int, String>{};
  String? Function(String stored) _resolveDownload = _storedPath;
  static String? _storedPath(String stored) => stored;

  EpisodeRecord? current;
  Duration position = Duration.zero;
  bool isPlaying = false;
  bool loading = false;
  bool _demoPlayback = false;
  bool _selectingEpisode = false;

  /// Bumped by each [playEpisode]; an older call still loading stops when a
  /// newer one starts, instead of finishing over it.
  int _playGeneration = 0;

  /// A queue change that arrived while an episode was loading.
  List<EpisodeRecord>? _deferredQueue;

  /// The episode was put back at launch and is not loaded into the audio
  /// handler yet; the first play loads it at [position].
  bool _needsLoad = false;

  /// Where a freshly started episode should be. Until playback is seen near
  /// it, positions before it are not saved and the seek is retried: a seek
  /// sent before the source is ready can be dropped, which used to restart
  /// episodes from the beginning and then save that over the real position.
  Duration? _pendingResume;
  int _resumeAttempts = 0;
  static const _resumeTolerance = Duration(seconds: 5);
  bool _downloadSourceRefreshPending = false;
  int _lastPersistedSecond = -1;
  DateTime _lastPersistAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// How often the position is saved while playing.
  static const persistInterval = Duration(seconds: 15);
  double speed = 1;
  PlaybackPreferences globalPreferences = const PlaybackPreferences();
  final Map<int, PodcastPlaybackOverride> _podcastOverrides =
      <int, PodcastPlaybackOverride>{};
  SkipSilenceStrength skipSilence = SkipSilenceStrength.off;
  String skipSilenceDiagnostics = appStrings.silenceSkippingOff;
  DateTime? sleepTimerEndsAt;
  bool sleepAtEpisodeEnd = false;
  String? error;
  bool errorCanRetry = false;

  /// The loaded media's length when known, else the feed's.
  Duration get duration {
    final media = _mediaDuration;
    if (media != null && media > Duration.zero) return media;
    return Duration(seconds: current?.durationSeconds ?? 0);
  }

  Duration? _mediaDuration;

  List<PodcastChapter> get chapters {
    final episode = current;
    if (episode == null) return const <PodcastChapter>[];
    return ChapterParser.parse(
      episode.chaptersJson,
      description: episode.description,
    );
  }

  PodcastChapter? get currentChapter {
    PodcastChapter? active;
    for (final chapter in chapters) {
      if (chapter.start > position) break;
      active = chapter;
    }
    return active;
  }

  Duration? get sleepTimerRemaining {
    final end = sleepTimerEndsAt;
    if (end == null) return null;
    final remaining = end.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  bool get hasPodcastSpeedOverride =>
      current != null && _podcastOverrides[current!.podcastId]?.speed != null;

  bool get hasPodcastSkipSilenceOverride =>
      current != null &&
      _podcastOverrides[current!.podcastId]?.skipSilence != null;

  /// Plays [episode]; never pauses. A Play button or a chapter tap on the
  /// episode already playing keeps it playing (only [toggle] pauses).
  Future<void> playEpisode(EpisodeRecord episode) async {
    if (current?.id == episode.id && !_needsLoad) {
      if (!isPlaying) await toggle();
      return;
    }

    final generation = ++_playGeneration;
    bool superseded() => generation != _playGeneration;
    await _settingsReady;
    _needsLoad = false;
    await _persist();
    final storedEpisode = await database.episodeById(episode.id);
    if (superseded()) return;
    _playbackTrace(
      'playEpisode id=${episode.id} uiPosition=${episode.positionSeconds}s '
      'databasePosition=${storedEpisode?.positionSeconds}s '
      'currentId=${current?.id}',
    );
    _completedEpisodeIds.remove(episode.id);
    current = episode;
    _mediaDuration = null;
    unawaited(_hydrateChapters(episode));
    // The stored row is fresher than a copy a screen or this controller may
    // still hold: a sync may have brought progress from another device, and
    // a seek made while the episode was restored is written there too.
    final finished =
        (storedEpisode?.completed ?? episode.completed) ||
        _nearEnd(storedEpisode ?? episode);
    // A finished episode plays again from the start, rather than from its
    // last second, where it would end at once.
    final resumePosition = finished
        ? Duration.zero
        : Duration(seconds: (storedEpisode ?? episode).positionSeconds);
    position = resumePosition;
    _pendingResume = resumePosition > const Duration(seconds: 10)
        ? resumePosition
        : null;
    _resumeAttempts = 0;
    _lastPersistedSecond = -1;
    loading = true;
    error = null;
    errorCanRetry = false;
    _selectEffectiveSettings(episode.podcastId);
    notifyListeners();

    try {
      await moveToFrontOfQueue?.call(episode.id);
    } catch (_) {
      // Playback matters more than the queue order.
    }
    if (superseded()) return;

    if (episode.audioUrl.trim().isEmpty) {
      _demoPlayback = true;
      await _handler.stop();
      isPlaying = true;
      loading = false;
      notifyListeners();
      return;
    }

    _demoPlayback = false;
    _selectingEpisode = true;
    try {
      final storedQueue = await database.watchQueue().first;
      final playableQueue = storedQueue
          .where((item) => item.audioUrl.trim().isNotEmpty)
          .toList();
      if (!playableQueue.any((item) => item.id == episode.id)) {
        playableQueue.insert(0, episode);
      }

      _episodesById
        ..clear()
        ..addEntries(playableQueue.map((item) => MapEntry(item.id, item)));
      final queue = await _mediaItems(playableQueue);
      final activeIndex = playableQueue.indexWhere(
        (item) => item.id == episode.id,
      );
      _playbackTrace(
        'selectQueue id=${episode.id} index=$activeIndex '
        'resume=${resumePosition.inSeconds}s queueSize=${queue.length}',
      );

      if (superseded()) return;
      await _handler.updateQueue(queue);
      _playbackQueueIds = playableQueue
          .map((episode) => episode.id)
          .toList(growable: false);
      _playbackQueueAudioUrls = _audioUrls(queue);
      if (superseded()) return;
      await _handler.skipToQueueItem(activeIndex);
      // `updateQueue` deliberately avoids preloading network media. Prepare
      // the selected source before seeking: on Android, an idle ExoPlayer can
      // report an accepted seek and then reset it when `play()` loads media.
      await _handler.prepare();
      // Queue selection briefly reports its initial position (zero) through
      // the playback-state stream. Keep the persisted resume point captured
      // above so that transient state cannot change the requested seek.
      if (superseded()) return;
      await _seekPlayer(resumePosition);
      _playbackTrace(
        'seekSent id=${episode.id} requested=${resumePosition.inSeconds}s '
        'controllerPosition=${position.inSeconds}s',
      );
      await _handler.setSpeed(speed);
      await _applySkipSilence();
      isPlaying = true;
      unawaited(_playGuarded());
    } catch (_) {
      if (!superseded()) {
        isPlaying = false;
        error = appStrings.episodeCouldNotPlay;
        errorCanRetry = true;
      }
    } finally {
      // A newer call owns the loading state now.
      if (!superseded()) {
        _selectingEpisode = false;
        loading = false;
        if (_downloadSourceRefreshPending) {
          _refreshPlaybackSourcesWhenReady();
        }
        final deferred = _deferredQueue;
        _deferredQueue = null;
        if (deferred != null) unawaited(syncQueue(deferred));
        notifyListeners();
      }
    }
  }

  Future<void> toggle() async {
    if (current == null) return;
    if (_needsLoad) return playEpisode(current!);
    if (_demoPlayback) {
      isPlaying = !isPlaying;
      if (!isPlaying) await _persist();
    } else if (isPlaying) {
      isPlaying = false;
      await _handler.pause();
      await _persist();
    } else {
      error = null;
      errorCanRetry = false;
      isPlaying = true;
      notifyListeners();
      await _seekToStoredProgress(current!);
      unawaited(_playGuarded());
    }
    notifyListeners();
  }

  /// Before resuming a paused episode, moves to its stored position if a
  /// sync changed it while paused (progress made on another device).
  Future<void> _seekToStoredProgress(EpisodeRecord episode) async {
    final EpisodeRecord? stored;
    try {
      stored = await database.episodeById(episode.id);
    } catch (_) {
      return;
    }
    if (stored == null || stored.completed || current?.id != episode.id) return;
    final target = Duration(seconds: stored.positionSeconds);
    if ((target - position).abs() <= _resumeTolerance) return;
    _playbackTrace(
      'resumeFromStore id=${episode.id} memory=${position.inSeconds}s '
      'stored=${target.inSeconds}s',
    );
    position = target;
    _lastPersistedSecond = target.inSeconds;
    await _seekPlayer(target);
  }

  Future<void> _playGuarded() async {
    unawaited(NotificationPermission.requestOnce());
    try {
      await _handler.play();
    } catch (_) {
      if (error == null) {
        isPlaying = false;
        error = appStrings.episodeCouldNotPlayRetry;
        errorCanRetry = true;
        notifyListeners();
      }
    }
  }

  static bool _nearEnd(EpisodeRecord episode) =>
      episode.durationSeconds > 0 &&
      episode.positionSeconds >= episode.durationSeconds - 30;

  Future<void> seek(Duration target) async {
    final end = duration;
    final bounded = target < Duration.zero
        ? Duration.zero
        : end > Duration.zero && target > end
        ? end
        : target;
    position = bounded;
    _pendingResume = null;
    if (!_demoPlayback && !_needsLoad) await _seekPlayer(bounded);
    final episode = current;
    final seekRecorder = recordSeek;
    if (episode != null && seekRecorder != null) {
      _lastPersistedSecond = position.inSeconds;
      await seekRecorder(episode, position);
    } else {
      await _persist();
    }
    notifyListeners();
  }

  Future<void> skip(int seconds) => seek(position + Duration(seconds: seconds));

  Future<void> previous() async {
    await _persist();
    await _handler.skipToPrevious();
  }

  Future<void> next() async {
    await _persist();
    await _handler.skipToNext();
  }

  Future<void> setSpeed(double value, {bool forPodcast = false}) async {
    await _settingsReady;
    final normalized = (value.clamp(0.5, 3.0) * 20).round() / 20;
    final episode = current;
    if (forPodcast && episode != null) {
      final existing =
          _podcastOverrides[episode.podcastId] ??
          const PodcastPlaybackOverride();
      final updated = PodcastPlaybackOverride(
        speed: normalized,
        skipSilence: existing.skipSilence,
      );
      _podcastOverrides[episode.podcastId] = updated;
      await database.setPodcastPlaybackOverride(episode.podcastId, updated);
    } else {
      globalPreferences = PlaybackPreferences(
        speed: normalized,
        skipSilence: globalPreferences.skipSilence,
      );
      await database.setGlobalPlaybackPreferences(globalPreferences);
    }
    speed = normalized;
    if (!_demoPlayback) await _handler.setSpeed(normalized);
    notifyListeners();
  }

  Future<void> clearPodcastSpeedOverride() async {
    await _settingsReady;
    final episode = current;
    if (episode == null) return;
    final existing =
        _podcastOverrides[episode.podcastId] ?? const PodcastPlaybackOverride();
    final updated = PodcastPlaybackOverride(skipSilence: existing.skipSilence);
    await _savePodcastOverride(episode.podcastId, updated);
    speed = globalPreferences.speed;
    if (!_demoPlayback) await _handler.setSpeed(speed);
    notifyListeners();
  }

  Future<void> setSkipSilence(
    SkipSilenceStrength value, {
    bool forPodcast = false,
  }) async {
    await _settingsReady;
    final episode = current;
    if (forPodcast && episode != null) {
      final existing =
          _podcastOverrides[episode.podcastId] ??
          const PodcastPlaybackOverride();
      final updated = PodcastPlaybackOverride(
        speed: existing.speed,
        skipSilence: value,
      );
      await _savePodcastOverride(episode.podcastId, updated);
    } else {
      globalPreferences = PlaybackPreferences(
        speed: globalPreferences.speed,
        skipSilence: value,
      );
      await database.setGlobalPlaybackPreferences(globalPreferences);
    }
    skipSilence = value;
    await _applySkipSilence();
    notifyListeners();
  }

  Future<void> clearPodcastSkipSilenceOverride() async {
    await _settingsReady;
    final episode = current;
    if (episode == null) return;
    final existing =
        _podcastOverrides[episode.podcastId] ?? const PodcastPlaybackOverride();
    await _savePodcastOverride(
      episode.podcastId,
      PodcastPlaybackOverride(speed: existing.speed),
    );
    skipSilence = globalPreferences.skipSilence;
    await _applySkipSilence();
    notifyListeners();
  }

  Future<void> setSleepTimer(
    Duration? duration, {
    bool endOfEpisode = false,
  }) async {
    await _settingsReady;
    sleepTimerEndsAt = duration == null ? null : DateTime.now().add(duration);
    sleepAtEpisodeEnd = endOfEpisode;
    await _handler.customAction(setSleepTimerAction, <String, dynamic>{
      if (duration != null) 'seconds': duration.inSeconds,
      'endOfEpisode': endOfEpisode,
    });
    notifyListeners();
  }

  /// Whether [state] describes the current episode. When the player moves to
  /// another queue item, its new index and position (about zero) arrive
  /// before the new media item; crediting them to the episode still marked
  /// current would save that episode at the next one's position.
  bool _describesCurrent(PlaybackState state) {
    final index = state.queueIndex;
    final active = current;
    if (index == null || active == null || _selectingEpisode) return true;
    if (index < 0 || index >= _playbackQueueIds.length) return true;
    return _playbackQueueIds[index] == active.id;
  }

  void _onPlaybackState(PlaybackState state) {
    final wasPlaying = isPlaying;
    final before = _playbackState;
    _playbackState = state;
    if (_demoPlayback || _needsLoad) return;
    if (!_describesCurrent(state)) return;
    final externalSeek = _isExternalSeek(before, state);
    isPlaying =
        state.playing &&
        state.processingState != AudioProcessingState.completed;
    loading =
        state.processingState == AudioProcessingState.loading ||
        state.processingState == AudioProcessingState.buffering;
    position = state.position;
    if (_selectingEpisode) {
      _playbackTrace(
        'selectionState id=${current?.id} '
        'processing=${state.processingState.name} '
        'position=${state.position.inMilliseconds}ms '
        'playing=${state.playing}',
      );
    }
    if (!_selectingEpisode) speed = state.speed;
    if (state.processingState == AudioProcessingState.error) {
      error ??= appStrings.episodeCouldNotPlayRetry;
      errorCanRetry = true;
    }
    if (externalSeek) {
      // A seek from the lock screen, notification, headset or car: save it
      // as a seek, so a rewind is kept like one made in the app.
      final episode = current!;
      _lastPersistedSecond = position.inSeconds;
      final recorder = recordSeek;
      unawaited(
        recorder != null
            ? recorder(episode, position)
            : _recordPosition(episode, position),
      );
    } else if (wasPlaying && !isPlaying) {
      unawaited(_persist());
    }
    notifyListeners();
  }

  /// When the app last asked the player to seek; jumps soon after are its
  /// own.
  DateTime _lastOwnSeekAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> _seekPlayer(Duration target) {
    _lastOwnSeekAt = DateTime.now();
    return _handler.seek(target);
  }

  /// Whether [next] jumped away from where [previous] said playback would be,
  /// in the same item, without the app asking: a seek made outside the app.
  bool _isExternalSeek(PlaybackState previous, PlaybackState next) {
    if (current == null ||
        _selectingEpisode ||
        _pendingResume != null ||
        previous.queueIndex != next.queueIndex ||
        DateTime.now().difference(_lastOwnSeekAt) < ownSeekWindow) {
      return false;
    }
    const steady = {AudioProcessingState.ready, AudioProcessingState.buffering};
    if (!steady.contains(previous.processingState) ||
        !steady.contains(next.processingState)) {
      return false;
    }
    final elapsed = next.updateTime.difference(previous.updateTime);
    final expected = previous.playing
        ? previous.updatePosition + elapsed * previous.speed
        : previous.updatePosition;
    final jump = next.updatePosition - expected;
    // Skipping silence runs ahead of the clock; only rewinds count then.
    if (skipSilence != SkipSilenceStrength.off && jump > Duration.zero) {
      return false;
    }
    return jump.abs() > _externalSeekThreshold;
  }

  @visibleForTesting
  static Duration ownSeekWindow = const Duration(seconds: 2);
  static const _externalSeekThreshold = Duration(seconds: 4);

  void _onMediaItem(MediaItem? item) {
    if (item == null || _demoPlayback) return;
    final episodeId = episodeIdForMediaItem(item);
    if (episodeId != null && episodeId == current?.id) {
      final known = item.duration;
      if (known != null && known > Duration.zero && known != _mediaDuration) {
        _mediaDuration = known;
        notifyListeners();
      }
    }
    if (_selectingEpisode) return;
    final episode = episodeId == null ? null : _episodesById[episodeId];
    if (episode == null || episode.id == current?.id) return;

    final previousEpisode = current;
    // Position only follows states that describe the current episode, so
    // this is where the previous episode really was.
    final previousPosition = position;
    current = episode;
    _mediaDuration = item.duration;
    _pendingResume = null;
    unawaited(_hydrateChapters(episode));
    position = _playbackState.position;
    _lastPersistedSecond = -1;
    _selectEffectiveSettings(episode.podcastId);
    unawaited(_applyEffectiveSettings());
    if (previousEpisode != null &&
        !_completedEpisodeIds.contains(previousEpisode.id)) {
      unawaited(_recordPosition(previousEpisode, previousPosition));
    }
    unawaited(_resumeAdvanced(episode));
    notifyListeners();
  }

  /// Auto-advance, skips and headset next/previous start the new item at
  /// 0:00; move it to where the listener left it, guarded like a fresh start
  /// so 0:00 is never saved over that position.
  Future<void> _resumeAdvanced(EpisodeRecord episode) async {
    final EpisodeRecord? stored;
    try {
      stored = await database.episodeById(episode.id);
    } catch (_) {
      return;
    }
    if (stored == null || stored.completed || current?.id != episode.id) return;
    final target = Duration(seconds: stored.positionSeconds);
    if (target <= const Duration(seconds: 10)) return;
    _playbackTrace(
      'resumeAdvanced id=${episode.id} target=${target.inSeconds}s '
      'at=${position.inSeconds}s',
    );
    _pendingResume = target;
    _resumeAttempts = 0;
    position = target;
    _lastPersistedSecond = target.inSeconds;
    notifyListeners();
    await _seekPlayer(target);
  }

  Future<void> syncQueue(List<EpisodeRecord> storedQueue) async {
    final active = current;
    if (active == null || _demoPlayback) return;
    if (_selectingEpisode || loading) {
      // Applied once the episode has loaded, rather than dropped.
      _deferredQueue = storedQueue;
      return;
    }
    await _syncPlaybackQueue(storedQueue, active);
  }

  /// [resolve] turns a job's stored file name into a path on this device,
  /// or null while the downloads directory is not known yet.
  void syncDownloadJobs(
    List<DownloadJobRecord> jobs, {
    String? Function(String stored)? resolve,
  }) {
    if (resolve != null) _resolveDownload = resolve;
    final completedPaths = <int, String>{
      for (final job in jobs)
        if (job.state == 'completed')
          job.episodeId: ?_resolveDownload(job.filePath),
    };
    final hasNewCompletedSource = completedPaths.entries.any(
      (entry) => _completedDownloadPaths[entry.key] != entry.value,
    );
    for (final entry in _completedDownloadPaths.entries) {
      if (completedPaths[entry.key] != entry.value) {
        // Removed or replaced: its silence map, if any, is for another file.
        _silenceMapsSent.remove(entry.key);
        _silenceScanFailed.remove(entry.key);
      }
    }
    _completedDownloadPaths = completedPaths;
    if (!hasNewCompletedSource) return;
    unawaited(_prepareSilenceMaps());

    _refreshPlaybackSourcesWhenReady();
  }

  void _refreshPlaybackSourcesWhenReady() {
    final active = current;
    if (active == null || _demoPlayback) return;
    if (_selectingEpisode) {
      _downloadSourceRefreshPending = true;
      return;
    }
    _downloadSourceRefreshPending = false;
    unawaited(_refreshPlaybackSources(active.id));
  }

  Future<void> _refreshPlaybackSources(int activeEpisodeId) async {
    final active = current;
    if (active == null || active.id != activeEpisodeId) return;
    final storedQueue = await database.watchQueue().first;
    final refreshedActive = await database.episodeById(activeEpisodeId);
    if (current?.id != activeEpisodeId) return;
    await _syncPlaybackQueue(storedQueue, refreshedActive ?? active);
  }

  Future<void> _syncPlaybackQueue(
    List<EpisodeRecord> storedQueue,
    EpisodeRecord active,
  ) async {
    final playableQueue = storedQueue
        .where((episode) => episode.audioUrl.trim().isNotEmpty)
        .toList();
    if (!playableQueue.any((episode) => episode.id == active.id)) {
      playableQueue.insert(0, active);
    }
    final ids = playableQueue
        .map((episode) => episode.id)
        .toList(growable: false);
    final queue = await _mediaItems(playableQueue);
    final audioUrls = _audioUrls(queue);
    _episodesById
      ..clear()
      ..addEntries(
        playableQueue.map((episode) => MapEntry(episode.id, episode)),
      );
    if (listEquals(ids, _playbackQueueIds) &&
        listEquals(audioUrls, _playbackQueueAudioUrls)) {
      return;
    }
    try {
      await _handler.updateQueue(queue);
      _playbackQueueIds = ids;
      _playbackQueueAudioUrls = audioUrls;
      unawaited(_prepareSilenceMaps());
    } catch (_) {
      // Playback continues on its existing queue. A later database emission
      // retries the update without replacing the active episode in the UI.
    }
  }

  Future<List<MediaItem>> _mediaItems(List<EpisodeRecord> episodes) async {
    final paths = await database.completedDownloadPaths(
      episodes.map((episode) => episode.id),
    );
    return episodes
        .map(
          (episode) => mediaItemForEpisode(
            episode,
            localPath: switch (paths[episode.id]) {
              final stored? => _resolveDownload(stored),
              null => null,
            },
          ),
        )
        .toList(growable: false);
  }

  List<String> _audioUrls(List<MediaItem> items) => items
      .map((item) => item.extras?[audioUrlExtra] as String? ?? '')
      .toList(growable: false);

  void _onCustomEvent(dynamic event) {
    if (event is! Map) return;
    final type = event[playbackEventType];
    final rawEpisodeId = event[episodeIdExtra];
    final episodeId = rawEpisodeId is int
        ? rawEpisodeId
        : int.tryParse('$rawEpisodeId');
    if (type == playbackCompletionEvent && episodeId != null) {
      final eventId = '${event['eventId']}';
      if (!_handledCompletionEvents.add(eventId)) return;
      final episode = _episodesById[episodeId];
      if (episode == null) return;
      _completedEpisodeIds.add(episodeId);
      unawaited(_completeEpisode(episode));
      return;
    }
    if (type == playbackErrorEvent) {
      final episode = episodeId == null ? null : _episodesById[episodeId];
      final title = episode?.title ?? appStrings.thisEpisode;
      final willSkip = event['willSkip'] == true;
      error = willSkip
          ? appStrings.playbackErrorSkipped(title)
          : appStrings.playbackErrorRetry(title);
      errorCanRetry = !willSkip;
      notifyListeners();
      return;
    }
    if (type == sleepTimerExpiredEvent) {
      sleepTimerEndsAt = null;
      sleepAtEpisodeEnd = false;
      isPlaying = false;
      notifyListeners();
      return;
    }
    if (type == skipSilenceDiagnosticEvent) {
      _onSilenceReport(event);
      notifyListeners();
    }
  }

  Future<void> _loadSettings() async {
    globalPreferences = await database.playbackPreferences();
    _podcastOverrides
      ..clear()
      ..addAll(await database.podcastPlaybackOverrides());
    if (current == null) {
      speed = globalPreferences.speed;
      skipSilence = globalPreferences.skipSilence;
    }
    notifyListeners();
  }

  /// Puts the last unfinished episode back in the player, paused, so the
  /// app reopens where it was left.
  Future<void> _restoreLastPlayed() async {
    if (current != null) return;
    final EpisodeRecord? episode;
    try {
      episode = await database.lastPlayedEpisode();
    } catch (_) {
      return;
    }
    if (episode == null || current != null) return;
    _showPaused(episode);
  }

  /// After a sync: when another device has played a different episode more
  /// recently than the one paused here (or finished this one), switches to
  /// it, paused at that device's position, as the app would on reopening.
  /// Playback in progress here is left alone.
  Future<void> followLatestPlayback() async {
    await _settingsReady;
    bool busy() =>
        _disposed || _demoPlayback || isPlaying || loading || _selectingEpisode;
    if (busy()) return;
    final active = current;
    final EpisodeRecord? latest;
    final EpisodeRecord? stored;
    try {
      latest = await database.lastPlayedEpisode();
      stored = active == null ? null : await database.episodeById(active.id);
    } catch (_) {
      return;
    }
    if (latest == null || latest.id == active?.id) return;
    if (busy() || current?.id != active?.id) return;
    if (!supersedes(latest, stored)) return;
    _playbackTrace('followLatest from=${active?.id} to=${latest.id}');
    if (active != null && !_needsLoad) {
      // The paused episode's position was saved when it paused. Stopping
      // drops it from the lock screen, whose play button would resume it.
      _playGeneration++;
      _playbackQueueIds = const <int>[];
      _playbackQueueAudioUrls = const <String>[];
      try {
        await _handler.stop();
      } catch (_) {}
    }
    _showPaused(latest);
  }

  /// Whether [latest], played most recently, replaces [stored], the
  /// episode in the player: it was finished, or played before [latest].
  @visibleForTesting
  static bool supersedes(EpisodeRecord latest, EpisodeRecord? stored) {
    if (stored == null || stored.completed) return true;
    final storedAt = stored.playbackUpdatedAt;
    final latestAt = latest.playbackUpdatedAt;
    if (storedAt == null) return true;
    return latestAt != null && latestAt.isAfter(storedAt);
  }

  void _showPaused(EpisodeRecord episode) {
    current = episode;
    position = Duration(seconds: episode.positionSeconds);
    isPlaying = false;
    _needsLoad = true;
    _mediaDuration = null;
    _pendingResume = null;
    _lastPersistedSecond = episode.positionSeconds;
    _selectEffectiveSettings(episode.podcastId);
    unawaited(_hydrateChapters(episode));
    notifyListeners();
  }

  Future<void> _hydrateChapters(EpisodeRecord episode) async {
    final loader = _loadChapters;
    if (loader == null || episode.chaptersJson != '[]') return;
    final metadata = await loader(episode);
    if (metadata == '[]' || current?.id != episode.id) return;
    final hydrated = episode.copyWith(chaptersJson: metadata);
    current = hydrated;
    _episodesById[episode.id] = hydrated;
    notifyListeners();
  }

  void _selectEffectiveSettings(int podcastId) {
    final override = _podcastOverrides[podcastId];
    speed = override?.speed ?? globalPreferences.speed;
    skipSilence = override?.skipSilence ?? globalPreferences.skipSilence;
  }

  Future<void> _applyEffectiveSettings() async {
    if (_demoPlayback) return;
    await _handler.setSpeed(speed);
    await _applySkipSilence();
  }

  Future<void> _applySkipSilence() async {
    if (_demoPlayback) {
      _refreshSilenceDiagnostics();
      return;
    }
    final result = await _handler.customAction(
      setSkipSilenceAction,
      <String, dynamic>{'strength': skipSilence.name},
    );
    if (result is Map) _onSilenceReport(result);
    unawaited(_prepareSilenceMaps());
  }

  void _onSilenceReport(Map event) {
    _silenceMode = '${event['mode'] ?? SilenceMode.off}';
    final error = event['error'];
    _silenceError = error == null ? null : '$error';
    _refreshSilenceDiagnostics();
  }

  void _refreshSilenceDiagnostics() {
    skipSilenceDiagnostics = _silenceDiagnostics();
  }

  String _silenceDiagnostics() {
    if (skipSilence == SkipSilenceStrength.off) {
      return appStrings.silenceSkippingOff;
    }
    if (_demoPlayback) return appStrings.silenceSkippingDemo;
    final error = _silenceError;
    if (error != null) return appStrings.silenceSkippingFailed(error);
    if (_silenceMode == SilenceMode.map) {
      return appStrings.silenceSkippingDownloaded;
    }
    final id = current?.id;
    if (id != null && _completedDownloadPaths.containsKey(id)) {
      if (_silenceScanFailed.contains(id)) {
        // Android falls back to the player's own detector.
        if (_silenceMode != SilenceMode.native) {
          return appStrings.silenceSkippingScanFailed;
        }
      } else {
        return appStrings.silenceSkippingScanning;
      }
    }
    if (_silenceMode == SilenceMode.native) {
      return powerSavingAudio
          ? appStrings.silenceSkippingStreamingPowerSaving
          : appStrings.silenceSkippingStreaming;
    }
    return appStrings.silenceSkippingNeedsDownload;
  }

  /// Makes sure the handler has silence maps for the current and the next
  /// episode when they are downloaded, scanning files that have none yet.
  /// Each file is scanned once; the map is kept on its download job.
  Future<void> _prepareSilenceMaps() async {
    final active = current;
    if (_disposed ||
        _demoPlayback ||
        active == null ||
        skipSilence == SkipSilenceStrength.off) {
      return;
    }
    final ids = <int>[active.id];
    final index = _playbackQueueIds.indexOf(active.id);
    if (index >= 0 && index + 1 < _playbackQueueIds.length) {
      ids.add(_playbackQueueIds[index + 1]);
    }
    for (final id in ids) {
      final path = _completedDownloadPaths[id];
      if (path == null ||
          _silenceMapsSent.contains(id) ||
          _silenceScanning.contains(id) ||
          _silenceScanFailed.contains(id)) {
        continue;
      }
      _silenceScanning.add(id);
      _scanChain = _scanChain
          .then((_) => _loadOrScanSilences(id, path))
          .catchError((Object _) {});
    }
    _refreshSilenceDiagnostics();
    notifyListeners();
    await _scanChain;
  }

  Future<void> _loadOrScanSilences(int episodeId, String path) async {
    try {
      var map = SilenceMap.decode(await database.silenceMapFor(episodeId));
      if (map == null) {
        final levels = await levelScanner.scanLevels(path);
        map = levels == null
            ? const SilenceMap.failed()
            : silenceDetector.detect(levels);
        // Removed or replaced while it was being scanned.
        if (_disposed || _completedDownloadPaths[episodeId] != path) return;
        await database.setSilenceMap(episodeId, map.encode());
        _playbackTrace(
          'silenceScan id=$episodeId failed=${map.failed} '
          'ranges=${map.ranges.length} skipsMs=${map.skippedMs}',
        );
      }
      if (map.failed) {
        _silenceScanFailed.add(episodeId);
        return;
      }
      if (_disposed) return;
      await _handler.customAction(setSilenceMapAction, <String, dynamic>{
        'episodeId': episodeId,
        'ranges': map.toFlatList(),
      });
      _silenceMapsSent.add(episodeId);
    } finally {
      _silenceScanning.remove(episodeId);
      if (!_disposed) {
        _refreshSilenceDiagnostics();
        notifyListeners();
      }
    }
  }

  /// Waits for silence scans started so far, for tests.
  @visibleForTesting
  Future<void> get silenceScansSettled => _scanChain;

  Future<void> _savePodcastOverride(
    int podcastId,
    PodcastPlaybackOverride value,
  ) async {
    if (value.isEmpty) {
      _podcastOverrides.remove(podcastId);
    } else {
      _podcastOverrides[podcastId] = value;
    }
    await database.setPodcastPlaybackOverride(podcastId, value);
  }

  Future<void> _completeEpisode(EpisodeRecord episode) async {
    final completedPosition = episode.durationSeconds > 0
        ? Duration(seconds: episode.durationSeconds)
        : position;
    if (current?.id != episode.id ||
        _lastPersistedSecond != completedPosition.inSeconds) {
      if (current?.id == episode.id) {
        _lastPersistedSecond = completedPosition.inSeconds;
      }
      await _recordPosition(episode, completedPosition);
    }
    await _setCompleted(episode, true);
  }

  void dismissError() {
    error = null;
    errorCanRetry = false;
    notifyListeners();
  }

  Future<void> retry() async {
    if (current == null || _demoPlayback) return;
    loading = true;
    error = null;
    errorCanRetry = false;
    notifyListeners();
    try {
      await _seekPlayer(position);
      loading = false;
      isPlaying = true;
      notifyListeners();
      unawaited(_playGuarded());
    } catch (_) {
      isPlaying = false;
      error = appStrings.episodeCouldNotPlayRetry;
      errorCanRetry = true;
      loading = false;
      notifyListeners();
    }
  }

  void _tick() {
    final remaining = sleepTimerRemaining;
    if (remaining == Duration.zero && sleepTimerEndsAt != null) {
      sleepTimerEndsAt = null;
      sleepAtEpisodeEnd = false;
      if (_demoPlayback) isPlaying = false;
    }
    if (_demoPlayback && isPlaying && current != null) {
      position += Duration(milliseconds: (1000 * speed).round());
      if (duration > Duration.zero && position >= duration) {
        position = duration;
        isPlaying = false;
        final completed = current!;
        if (_completedEpisodeIds.add(completed.id)) {
          unawaited(_completeEpisode(completed));
        }
      }
      notifyListeners();
    } else if (!_demoPlayback &&
        isPlaying &&
        _describesCurrent(_playbackState)) {
      position = _playbackState.position;
      _checkResume();
      notifyListeners();
    }

    // Every 15 s of wall-clock time while playing. Matching playback
    // seconds against multiples of 15 skipped saves at speeds above 1×.
    final now = DateTime.now();
    if (isPlaying &&
        position > Duration.zero &&
        now.difference(_lastPersistAt) >= persistInterval - _tickSlack) {
      _lastPersistAt = now;
      unawaited(_persist(periodic: true));
    }
  }

  /// Re-sends the resume seek if playback started short of it.
  void _checkResume() {
    final target = _pendingResume;
    if (target == null || _selectingEpisode || loading) return;
    if (position >= target - _resumeTolerance) {
      _pendingResume = null;
      return;
    }
    if (_resumeAttempts >= 3) {
      _pendingResume = null;
      return;
    }
    _resumeAttempts++;
    _playbackTrace(
      'resumeRetry id=${current?.id} at=${position.inSeconds}s '
      'target=${target.inSeconds}s attempt=$_resumeAttempts',
    );
    position = target;
    unawaited(_seekPlayer(target));
  }

  /// Timers fire a little early or late; a background tick 15 s after the
  /// last save must still count as 15 s.
  static const _tickSlack = Duration(seconds: 1);

  /// How often the ticker runs, or null to stop it. Each tick wakes the
  /// CPU, so it runs once a second only while the screen can show it, every
  /// [persistInterval] in the background while playing to keep saving the
  /// position, and not at all otherwise.
  Duration? get _wantedTick {
    if (_disposed) return null;
    final timing = isPlaying || sleepTimerEndsAt != null;
    if (_demoPlayback || _foreground) {
      return timing ? const Duration(seconds: 1) : null;
    }
    return isPlaying ? persistInterval : null;
  }

  void _updateTicker() {
    final wanted = _wantedTick;
    if (wanted == _tickEvery && (_timer?.isActive ?? wanted == null)) return;
    _timer?.cancel();
    _tickEvery = wanted;
    _timer = wanted == null ? null : Timer.periodic(wanted, (_) => _tick());
  }

  /// How often the ticker runs now, for tests.
  @visibleForTesting
  Duration? get tickInterval => _timer == null ? null : _tickEvery;

  @override
  void notifyListeners() {
    _updateTicker();
    super.notifyListeners();
  }

  Future<void> _persist({bool periodic = false}) async {
    final episode = current;
    final pending = _pendingResume;
    if (pending != null && position < pending - _resumeTolerance) return;
    if (episode == null ||
        _completedEpisodeIds.contains(episode.id) ||
        position.inSeconds == _lastPersistedSecond) {
      return;
    }
    _lastPersistedSecond = position.inSeconds;
    final record = periodic
        ? (recordProgress ?? _recordPosition)
        : _recordPosition;
    await record(episode, position);
  }

  Future<void> flushPosition() => _persist();

  /// Runs one tick of the once-a-second timer, for tests.
  @visibleForTesting
  void tickForTest() => _tick();

  /// Completes once settings are loaded and the last episode is restored.
  @visibleForTesting
  Future<void> get ready => _settingsReady;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updateTicker();
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        unawaited(flushPosition());
      case AppLifecycleState.resumed:
        if (!_demoPlayback && !_needsLoad && current != null) {
          position = _playbackState.position;
          notifyListeners();
        }
    }
  }

  @override
  void dispose() {
    unawaited(_persist());
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(_playbackSubscription?.cancel());
    unawaited(_mediaItemSubscription?.cancel());
    unawaited(_customEventSubscription?.cancel());
    super.dispose();
  }
}

void _playbackTrace(String message) {
  if (kDebugMode) debugPrint('[PodpinePlayback][controller] $message');
}
