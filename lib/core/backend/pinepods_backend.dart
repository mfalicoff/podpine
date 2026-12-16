import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../sync/playback_sync.dart';
import 'podcast_backend.dart';
import '../../features/player/playback_options.dart';

class PinepodsException implements Exception {
  const PinepodsException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class PinepodsBackend
    implements
        PodcastBackend,
        EpisodeDownloadBackend,
        QueueControlBackend,
        PlaylistBackend,
        PlaybackEventBackend,
        BulkEpisodeBackend {
  PinepodsBackend({
    required String serverUrl,
    required this.apiKey,
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 15),
  }) : baseUri = Uri.parse(serverUrl.replaceFirst(RegExp(r'/+$'), '')),
       _client = client ?? http.Client();

  /// Podcast episodes and YouTube videos are numbered separately on the
  /// server, so the same number can name one of each. Videos get local ids
  /// above this; [serverEpisode] turns a local id back into the server's.
  static const youtubeIdOffset = 1 << 40;

  static ({int id, bool youtube}) serverEpisode(int localId) =>
      localId >= youtubeIdOffset
      ? (id: localId - youtubeIdOffset, youtube: true)
      : (id: localId, youtube: false);

  /// Episodes per page: the server's maximum.
  static const episodePageSize = 200;

  /// Set once the server turns out to have no `/progress` endpoint.
  bool _progressUnsupported = false;

  final Uri baseUri;
  final String apiKey;
  final Duration requestTimeout;
  final http.Client _client;

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    'Api-Key': apiKey,
  };

  Uri _uri(String path, [Map<String, String>? query]) =>
      baseUri.replace(path: '${baseUri.path}$path', queryParameters: query);

  Future<Object?> _get(String path, [Map<String, String>? query]) async {
    return _send(() => _client.get(_uri(path, query), headers: _headers));
  }

  Future<Object?> _post(
    String path,
    Map<String, Object?> body, [
    Map<String, String>? query,
  ]) async {
    return _send(
      () => _client.post(
        _uri(path, query),
        headers: _headers,
        body: jsonEncode(body),
      ),
    );
  }

  Future<Object?> _send(Future<http.Response> Function() request) async {
    try {
      return _decode(await request().timeout(requestTimeout));
    } on PinepodsException {
      rethrow;
    } on TimeoutException {
      throw const PinepodsException(
        'Pinepods did not respond before the request timed out.',
      );
    } on FormatException {
      throw const PinepodsException('Pinepods returned malformed JSON.');
    } on http.ClientException catch (error) {
      throw PinepodsException('Could not reach Pinepods: ${error.message}');
    }
  }

  Object? _decode(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PinepodsException(switch (response.statusCode) {
        401 => 'The API key was rejected by this server.',
        403 => 'The API key is not allowed to perform this action.',
        404 => 'The requested Pinepods endpoint was not found.',
        final code => 'Pinepods returned HTTP $code.',
      }, statusCode: response.statusCode);
    }
    if (response.body.trim().isEmpty) return null;
    return jsonDecode(response.body);
  }

  @override
  Future<int> verifyConnection() async {
    final check = await _get('/api/pinepods_check');
    if (check is! Map || !_bool(_field(check, 'pinepods_instance'))) {
      throw const PinepodsException('This URL is not a Pinepods server.');
    }
    await _get('/api/data/verify_key');
    final user = await _get('/api/data/get_user');
    if (user is Map) {
      final userId = _int(
        _field(user, 'retrieved_id') ?? _field(user, 'user_id'),
      );
      if (userId > 0) return userId;
    }
    throw const PinepodsException(
      'The server did not return a user for this API key.',
    );
  }

  @override
  Future<List<RemotePodcast>> getSubscriptions(int userId) async {
    final json = await _get('/api/data/return_pods/$userId');
    return _mapRows(json, 'pods', 'subscriptions', _podcastFromJson);
  }

  @override
  Future<List<RemoteEpisode>> getEpisodes(int userId) async {
    // The server returns at most 200 episodes a page, with the total.
    final episodes = <RemoteEpisode>[];
    final seen = <int>{};
    for (var page = 0; page < 50; page++) {
      final json = await _get('/api/data/return_episodes/$userId', {
        'limit': '$episodePageSize',
        'offset': '${episodes.length}',
      });
      final rows = _mapRows(json, 'episodes', 'episodes', _episodeFromJson);
      final fresh = [
        for (final episode in rows)
          if (seen.add(episode.id)) episode,
      ];
      episodes.addAll(fresh);
      final total = json is Map ? _field(json, 'total') : null;
      final more = total == null
          ? rows.length >= episodePageSize
          : episodes.length < _int(total);
      // An older server ignores the offset and repeats the first page.
      if (!more || fresh.isEmpty) break;
    }
    return episodes;
  }

  @override
  Future<List<RemotePlaylist>> getPlaylists(int userId) async {
    final json = await _get('/api/data/get_playlists', {'user_id': '$userId'});
    return _mapRows(json, 'playlists', 'playlists', _playlistFromJson);
  }

  @override
  Future<List<RemoteEpisode>> getPlaylistEpisodes(
    int userId,
    int playlistId,
  ) async {
    final json = await _get('/api/data/get_playlist_episodes', {
      'user_id': '$userId',
      'playlist_id': '$playlistId',
      'limit': '200',
      'offset': '0',
    });
    return _mapRows(json, 'episodes', 'playlist episodes', _episodeFromJson);
  }

  static RemotePlaylist _playlistFromJson(Map json) {
    final count = _field(json, 'episode_count');
    return RemotePlaylist(
      id: _int(_field(json, 'playlist_id')),
      name: '${_field(json, 'name') ?? ''}'.trim(),
      description: '${_field(json, 'description') ?? ''}'.trim(),
      episodeCount: count == null ? null : _int(count),
      isSystem: _bool(_field(json, 'is_system_playlist')),
    );
  }

  @override
  Future<List<RemoteEpisode>> getQueue(int userId) async {
    final json = await _get('/api/data/get_queued_episodes', {
      'user_id': '$userId',
    });
    return _mapRows(json, 'data', 'queue', _episodeFromJson);
  }

  @override
  Future<List<RemotePodcast>> searchPodcasts(
    String query, {
    String provider = 'podcast_index',
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final json = await _get('/api/data/proxy_search', {
      'query': trimmed,
      'index': provider,
    });
    if (json is! Map) {
      throw const PinepodsException(
        'Pinepods returned a malformed search response.',
      );
    }
    final rows = _field(json, 'feeds') ?? _field(json, 'results');
    if (rows is! List) {
      throw const PinepodsException(
        'Pinepods returned a malformed search response.',
      );
    }
    return rows
        .whereType<Map>()
        .map(
          (row) => provider == 'itunes'
              ? _itunesPodcastFromJson(row)
              : _searchPodcastFromJson(row),
        )
        .where((podcast) => podcast.feedUrl.trim().isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<RemotePodcast> getPodcastDetails(
    int userId,
    RemotePodcast podcast, {
    required bool subscribed,
  }) async {
    final json = await _get('/api/data/get_podcast_details_dynamic', {
      'user_id': '$userId',
      'podcast_title': podcast.title,
      'podcast_url': podcast.feedUrl,
      'podcast_index_id': '${podcast.podcastIndexId}',
      'added': '$subscribed',
      'display_only': 'true',
    });
    if (json is! Map) {
      throw const PinepodsException(
        'Pinepods returned malformed podcast details.',
      );
    }
    return RemotePodcast(
      id: _int(_field(json, 'podcastid')) > 0
          ? _int(_field(json, 'podcastid'))
          : podcast.id,
      title: _text(_field(json, 'podcastname'), podcast.title),
      author: _text(_field(json, 'author'), podcast.author),
      artworkUrl: _text(_field(json, 'artworkurl'), podcast.artworkUrl),
      description: _text(_field(json, 'description'), podcast.description),
      feedUrl: _text(_field(json, 'feedurl'), podcast.feedUrl),
      episodeCount: _int(_field(json, 'episodecount')) > 0
          ? _int(_field(json, 'episodecount'))
          : podcast.episodeCount,
      websiteUrl: _text(_field(json, 'websiteurl'), podcast.websiteUrl),
      categories: _categories(_field(json, 'categories')).isEmpty
          ? podcast.categories
          : _categories(_field(json, 'categories')),
      explicit: _field(json, 'explicit') == null
          ? podcast.explicit
          : _bool(_field(json, 'explicit')),
      podcastIndexId: _int(_field(json, 'podcastindexid')) > 0
          ? _int(_field(json, 'podcastindexid'))
          : podcast.podcastIndexId,
    );
  }

  @override
  Future<List<RemoteEpisode>> getPodcastEpisodes(
    int userId,
    RemotePodcast podcast, {
    required bool subscribed,
  }) async {
    final json = subscribed && podcast.id > 0
        ? await _get('/api/data/podcast_episodes', {
            'user_id': '$userId',
            'podcast_id': '${podcast.id}',
          })
        : await _get('/api/data/fetch_podcast_feed', {
            'podcast_feed': podcast.feedUrl,
          });
    if (json is! Map || _field(json, 'episodes') is! List) {
      throw const PinepodsException(
        'Pinepods returned malformed podcast episodes.',
      );
    }
    final rows = _field(json, 'episodes')! as List;
    return rows
        .whereType<Map>()
        .map((row) {
          return _episodeFromJson(
            row,
            fallbackPodcast: podcast,
            allowMissingId: !subscribed,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<int> subscribe(int userId, RemotePodcast podcast) async {
    final json = await _post('/api/data/add_podcast', {
      'podcast_values': {
        'pod_title': podcast.title,
        'pod_artwork': podcast.artworkUrl,
        'pod_author': podcast.author,
        'categories': {
          for (final (index, category) in podcast.categories.indexed)
            '$index': category,
        },
        'pod_description': podcast.description,
        'pod_episode_count': podcast.episodeCount,
        'pod_feed_url': podcast.feedUrl,
        'pod_website': podcast.websiteUrl,
        'pod_explicit': podcast.explicit,
        'user_id': userId,
      },
      'podcast_index_id': podcast.podcastIndexId,
    });
    if (json is! Map || !_bool(_field(json, 'success'))) {
      throw const PinepodsException('Pinepods could not add this podcast.');
    }
    return _int(_field(json, 'podcastid'));
  }

  @override
  Future<void> unsubscribe(int userId, RemotePodcast podcast) async {
    final json = await _post('/api/data/remove_podcast', {
      'podcast_name': podcast.title,
      'podcast_url': podcast.feedUrl,
      'user_id': userId,
    });
    if (json is Map &&
        _field(json, 'success') != null &&
        !_bool(_field(json, 'success'))) {
      throw const PinepodsException('Pinepods could not remove this podcast.');
    }
  }

  @override
  Future<String> getChapters(int userId, int localEpisodeId) async {
    final episodeId = serverEpisode(localEpisodeId).id;
    final json = await _get('/api/data/fetch_podcasting_2_data', {
      'episode_id': '$episodeId',
      'user_id': '$userId',
    });
    if (json is! Map) {
      throw const PinepodsException(
        'Pinepods returned malformed Podcasting 2.0 data.',
      );
    }
    return ChapterParser.normalizeMetadata(_field(json, 'chapters'));
  }

  @override
  Future<void> updatePlayback(int userId, int episodeId, Duration position) {
    final episode = serverEpisode(episodeId);
    return _post('/api/data/record_listen_duration', {
      'episode_id': episode.id,
      'user_id': userId,
      'listen_duration': position.inSeconds,
      'is_youtube': episode.youtube,
    });
  }

  @override
  Future<void> markCompleted(int userId, int episodeId, bool completed) {
    final episode = serverEpisode(episodeId);
    return _post(
      completed
          ? '/api/data/mark_episode_completed'
          : '/api/data/mark_episode_uncompleted',
      {
        'episode_id': episode.id,
        'user_id': userId,
        'is_youtube': episode.youtube,
      },
    );
  }

  /// Positions go to `/progress`, which keeps the newest observation by its
  /// timestamp, so an offline report sent late cannot overwrite newer
  /// listening from another device, and a rewind is kept. Servers without it
  /// get the untimed `record_listen_duration`.
  @override
  Future<void> updatePlaybackEvent(int userId, PlaybackSyncEvent event) async {
    switch (event.kind) {
      case PlaybackEventKind.completed || PlaybackEventKind.uncompleted:
        return markCompleted(userId, event.episodeId, event.completed);
      case PlaybackEventKind.progress || PlaybackEventKind.seek:
        if (!_progressUnsupported) {
          final episode = serverEpisode(event.episodeId);
          try {
            await _post('/api/data/progress', {
              'sent_at': DateTime.now().millisecondsSinceEpoch,
              'updates': [
                {
                  'episode_id': episode.id,
                  'is_youtube': episode.youtube,
                  'position': event.positionSeconds,
                  'at': event.occurredAt.millisecondsSinceEpoch,
                  if (event.durationSeconds > 0)
                    'duration': event.durationSeconds,
                },
              ],
            });
            return;
          } on PinepodsException catch (error) {
            if (error.statusCode != 404 && error.statusCode != 405) rethrow;
            _progressUnsupported = true;
          }
        }
        return updatePlayback(
          userId,
          event.episodeId,
          Duration(seconds: event.positionSeconds),
        );
    }
  }

  @override
  Future<void> markCompletedMany(int userId, List<int> episodeIds) => _bulk(
    '/api/data/bulk_mark_episodes_completed',
    userId,
    episodeIds,
    single: (id) => markCompleted(userId, id, true),
  );

  @override
  Future<void> addManyToQueue(int userId, List<int> episodeIds) => _bulk(
    '/api/data/bulk_queue_episodes',
    userId,
    episodeIds,
    extra: const {'position': 'bottom'},
    single: (id) => addToQueue(userId, id),
  );

  /// One request per kind (episodes, videos), in order. Servers without the
  /// bulk endpoint get one request per episode.
  Future<void> _bulk(
    String path,
    int userId,
    List<int> localIds, {
    Map<String, Object?> extra = const {},
    required Future<void> Function(int localId) single,
  }) async {
    final groups = <bool, List<int>>{};
    for (final localId in localIds) {
      final episode = serverEpisode(localId);
      groups.putIfAbsent(episode.youtube, () => []).add(episode.id);
    }
    for (final MapEntry(key: youtube, value: ids) in groups.entries) {
      try {
        await _post(path, {
          'episode_ids': ids,
          'user_id': userId,
          'is_youtube': youtube,
          ...extra,
        });
      } on PinepodsException catch (error) {
        if (error.statusCode != 404 && error.statusCode != 405) rethrow;
        for (final id in ids) {
          await single(youtube ? youtubeIdOffset + id : id);
        }
      }
    }
  }

  @override
  Future<void> addToQueue(int userId, int episodeId) {
    final episode = serverEpisode(episodeId);
    return _post('/api/data/queue_pod', {
      'episode_id': episode.id,
      'user_id': userId,
      'is_youtube': episode.youtube,
      // Last in line, whatever the listener's web setting; the app places
      // "play next" itself with a reorder.
      'position': 'bottom',
    });
  }

  @override
  Future<void> removeFromQueue(int userId, int episodeId) {
    final episode = serverEpisode(episodeId);
    return _post('/api/data/remove_queued_pod', {
      'episode_id': episode.id,
      'user_id': userId,
      'is_youtube': episode.youtube,
    });
  }

  @override
  Future<void> setEpisodeDownloaded(
    int userId,
    int episodeId,
    bool downloaded,
  ) => _post(
    downloaded
        ? '/api/data/bulk_download_episodes'
        : '/api/data/bulk_delete_downloaded_episodes',
    {
      'episode_ids': [serverEpisode(episodeId).id],
      'user_id': userId,
      'is_youtube': serverEpisode(episodeId).youtube,
    },
  );

  @override
  Future<void> reorderQueue(int userId, List<int> episodeIds) => _post(
    '/api/data/reorder_queue',
    {
      'episode_ids': [for (final id in episodeIds) serverEpisode(id).id],
    },
    {'user_id': '$userId'},
  );

  @override
  Future<void> clearQueue(int userId) =>
      _post('/api/data/clear_queue', {'user_id': userId});

  static List<T> _mapRows<T>(
    Object? response,
    String field,
    String resource,
    T Function(Map json) convert,
  ) {
    if (response is! Map) {
      throw PinepodsException(
        'Pinepods returned a malformed $resource response.',
      );
    }
    final rows = _field(response, field);
    if (rows is! List) {
      throw PinepodsException(
        'Pinepods returned a malformed $resource response.',
      );
    }
    return rows
        .map((row) {
          if (row is! Map) {
            throw PinepodsException(
              'Pinepods returned a malformed $resource item.',
            );
          }
          return convert(row);
        })
        .toList(growable: false);
  }

  static RemotePodcast _podcastFromJson(Map json) {
    final id = _int(_field(json, 'podcastid'));
    if (id <= 0) {
      throw const PinepodsException(
        'Pinepods returned a subscription without a valid podcast ID.',
      );
    }
    return RemotePodcast(
      id: id,
      title: '${_field(json, 'podcastname') ?? 'Untitled podcast'}',
      author: '${_field(json, 'author') ?? ''}',
      artworkUrl: '${_field(json, 'artworkurl') ?? ''}',
      description: '${_field(json, 'description') ?? ''}',
      feedUrl: '${_field(json, 'feedurl') ?? ''}',
      episodeCount: _int(_field(json, 'episodecount')),
      websiteUrl: '${_field(json, 'websiteurl') ?? ''}',
      categories: _categories(_field(json, 'categories')),
      explicit: _bool(_field(json, 'explicit')),
      podcastIndexId: _int(_field(json, 'podcastindexid')),
    );
  }

  static RemoteEpisode _episodeFromJson(
    Map json, {
    RemotePodcast? fallbackPodcast,
    bool allowMissingId = false,
  }) {
    var id = _int(_field(json, 'episodeid'));
    if (id <= 0 && allowMissingId) {
      id = _temporaryId(
        _text(
          _field(json, 'episodeurl') ?? _field(json, 'enclosure_url'),
          _text(
            _field(json, 'episodetitle') ?? _field(json, 'title'),
            'episode',
          ),
        ),
      );
    }
    if (id <= 0 && !allowMissingId) {
      throw const PinepodsException(
        'Pinepods returned an episode without a valid episode ID.',
      );
    }
    final queuePosition = _field(json, 'queueposition');
    final isYoutube = _bool(_field(json, 'is_youtube'));
    return RemoteEpisode(
      id: isYoutube && id > 0 ? youtubeIdOffset + id : id,
      podcastId: _int(_field(json, 'podcastid')) != 0
          ? _int(_field(json, 'podcastid'))
          : fallbackPodcast?.id ?? 0,
      podcastTitle: _text(
        _field(json, 'podcastname'),
        fallbackPodcast?.title ?? '',
      ),
      title: _text(
        _field(json, 'episodetitle') ?? _field(json, 'title'),
        'Untitled episode',
      ),
      description: _text(
        _field(json, 'episodedescription') ??
            _field(json, 'description') ??
            _field(json, 'content'),
        '',
      ),
      artworkUrl: _text(
        _field(json, 'episodeartwork') ?? _field(json, 'artwork'),
        fallbackPodcast?.artworkUrl ?? '',
      ),
      audioUrl: _text(
        _field(json, 'episodeurl') ?? _field(json, 'enclosure_url'),
        '',
      ),
      publishedAt: _dateTime(
        _field(json, 'episodepubdate') ?? _field(json, 'pub_date'),
      ),
      durationSeconds: _int(
        _field(json, 'episodeduration') ?? _field(json, 'duration'),
      ),
      positionSeconds: _int(_field(json, 'listenduration')),
      completed: _bool(_field(json, 'completed')),
      queued: _bool(_field(json, 'queued')),
      downloaded: _bool(_field(json, 'downloaded')),
      isYoutube: isYoutube,
      chaptersJson: ChapterParser.normalizeMetadata(
        _field(json, 'chapters') ?? _field(json, 'episode_chapters'),
      ),
      queuePosition: queuePosition == null ? null : _int(queuePosition),
      playbackUpdatedAt: _optionalDateTime(
        _field(json, 'playbackupdatedat') ??
            _field(json, 'listenupdatedat') ??
            _field(json, 'lastlistenedat'),
      ),
      playbackDeviceId: _optionalText(
        _field(json, 'playbackdeviceid') ?? _field(json, 'deviceid'),
      ),
    );
  }

  static RemotePodcast _searchPodcastFromJson(Map json) => RemotePodcast(
    id: 0,
    title: _text(_field(json, 'title'), 'Untitled podcast'),
    author: _text(_field(json, 'author'), _text(_field(json, 'ownername'), '')),
    artworkUrl: _text(
      _field(json, 'artwork'),
      _text(_field(json, 'image'), ''),
    ),
    description: _text(_field(json, 'description'), ''),
    feedUrl: _text(_field(json, 'url'), _text(_field(json, 'originalurl'), '')),
    episodeCount: _int(_field(json, 'episodecount')),
    websiteUrl: _text(_field(json, 'link'), ''),
    categories: _categories(_field(json, 'categories')),
    explicit: _bool(_field(json, 'explicit')),
    podcastIndexId: _int(_field(json, 'id')),
  );

  static RemotePodcast _itunesPodcastFromJson(Map json) => RemotePodcast(
    id: 0,
    title: _text(_field(json, 'trackname'), 'Untitled podcast'),
    author: _text(_field(json, 'artistname'), ''),
    artworkUrl: _text(
      _field(json, 'artworkurl600'),
      _text(_field(json, 'artworkurl100'), ''),
    ),
    description: '',
    feedUrl: _text(_field(json, 'feedurl'), ''),
    episodeCount: _int(_field(json, 'trackcount')),
    websiteUrl: _text(_field(json, 'collectionviewurl'), ''),
    categories: _categories(_field(json, 'genres')),
    explicit:
        _text(_field(json, 'collectionexplicitness'), '').toLowerCase() ==
        'explicit',
    podcastIndexId: 0,
  );

  static Object? _field(Map json, String name) {
    final expected = _canonicalKey(name);
    for (final entry in json.entries) {
      if (_canonicalKey('${entry.key}') == expected) return entry.value;
    }
    return null;
  }

  static String _canonicalKey(String key) =>
      key.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  static int _int(Object? value) => switch (value) {
    int number => number,
    num number => number.toInt(),
    String text => num.tryParse(text.trim())?.toInt() ?? 0,
    _ => 0,
  };

  static String _text(Object? value, String fallback) {
    if (value == null) return fallback;
    final text = '$value'.trim();
    return text.isEmpty || text.toLowerCase() == 'null' ? fallback : text;
  }

  static String? _optionalText(Object? value) {
    final text = _text(value, '');
    return text.isEmpty ? null : text;
  }

  static List<String> _categories(Object? value) {
    final values = switch (value) {
      Map map => map.values,
      List list => list,
      String text => text.split(','),
      _ => const <Object>[],
    };
    return values
        .map((item) => '$item'.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList(growable: false);
  }

  static int _temporaryId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return -(hash == 0 ? 1 : hash);
  }

  static bool _bool(Object? value) => switch (value) {
    bool boolean => boolean,
    num number => number != 0,
    String text => const {
      'true',
      '1',
      'yes',
      'y',
      'on',
    }.contains(text.trim().toLowerCase()),
    _ => false,
  };

  static DateTime _dateTime(Object? value) {
    if (value is num) {
      final milliseconds = value.abs() < 100000000000 ? value * 1000 : value;
      return DateTime.fromMillisecondsSinceEpoch(
        milliseconds.toInt(),
        isUtc: true,
      );
    }
    final text = '$value'.trim();
    final parsedNumber = num.tryParse(text);
    if (parsedNumber != null) return _dateTime(parsedNumber);
    // Pinepods sends naive timestamps ("2026-05-01T09:30:00") that are UTC;
    // parsed as they are, they would be read as local time.
    final naive = RegExp(
      r'^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?$',
    ).hasMatch(text);
    return DateTime.tryParse(naive ? '${text}Z' : text)?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  static DateTime? _optionalDateTime(Object? value) {
    if (value == null || '$value'.trim().isEmpty) return null;
    final parsed = _dateTime(value);
    return parsed.millisecondsSinceEpoch == 0 ? null : parsed;
  }
}
