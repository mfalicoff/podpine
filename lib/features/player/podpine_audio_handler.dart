import '../../core/l10n.dart';
import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/database/app_database.dart';
import 'silence_map.dart';

const episodeIdExtra = 'episodeId';
const audioUrlExtra = 'audioUrl';
const playbackEventType = 'type';
const playbackCompletionEvent = 'episodeCompleted';
const playbackErrorEvent = 'playbackError';
const sleepTimerExpiredEvent = 'sleepTimerExpired';
const skipSilenceDiagnosticEvent = 'skipSilenceDiagnostic';
const setSkipSilenceAction = 'setSkipSilence';
const setSleepTimerAction = 'setSleepTimer';

/// Hands the audio handler the silences of a downloaded episode:
/// `{episodeId: int, ranges: [start, end, ...]}` in milliseconds.
const setSilenceMapAction = 'setSilenceMap';

/// How silences are being skipped in the current item, reported in
/// [skipSilenceDiagnosticEvent] events as `mode`.
abstract final class SilenceMode {
  static const off = 'off';

  /// Jumping over the silences found when the download was scanned.
  static const map = 'map';

  /// The player's own detector, which works on the decoded audio as it
  /// plays (Android only).
  static const native = 'native';

  /// Not available for this item (a stream on iOS).
  static const unavailable = 'unavailable';
}

MediaItem mediaItemForEpisode(EpisodeRecord episode, {String? localPath}) {
  final artwork = Uri.tryParse(episode.artworkUrl.trim());
  return MediaItem(
    id: 'podpine:episode:${episode.id}',
    title: episode.title,
    album: episode.podcastTitle,
    artist: episode.podcastTitle,
    duration: episode.durationSeconds > 0
        ? Duration(seconds: episode.durationSeconds)
        : null,
    artUri: artwork != null && artwork.hasScheme ? artwork : null,
    displayTitle: episode.title,
    displaySubtitle: episode.podcastTitle,
    displayDescription: episode.description,
    extras: <String, dynamic>{
      episodeIdExtra: episode.id,
      audioUrlExtra: localPath == null
          ? episode.audioUrl
          : Uri.file(localPath).toString(),
    },
  );
}

int? episodeIdForMediaItem(MediaItem item) {
  final value = item.extras?[episodeIdExtra];
  return value is int ? value : int.tryParse('$value');
}

/// [powerSavingAudio] lets Android hand decoding to the audio chip when it
/// can; it is fixed for the life of the player.
Future<PodpineAudioHandler> initializeAudioService({
  bool powerSavingAudio = false,
}) => AudioService.init(
  builder: () => PodpineAudioHandler(powerSavingAudio: powerSavingAudio),
  config: AudioServiceConfig(
    androidNotificationChannelId: 'app.podpine.podpine.playback',
    androidNotificationChannelName: appStrings.playbackChannelName,
    androidNotificationChannelDescription:
        appStrings.playbackChannelDescription,
    androidNotificationIcon: 'drawable/ic_stat_podpine',
    androidNotificationOngoing: true,
    androidStopForegroundOnPause: true,
    notificationColor: Color(0xFF111111),
    fastForwardInterval: Duration(seconds: 30),
    rewindInterval: Duration(seconds: 15),
    preloadArtwork: true,
  ),
);

/// Owns the one [AudioPlayer] used by the app and exposes it to the operating
/// system through [audio_service]. UI code talks to this handler rather than
/// creating a second foreground-only player.
class PodpineAudioHandler extends BaseAudioHandler with SeekHandler {
  PodpineAudioHandler({bool powerSavingAudio = false})
    : _player = AudioPlayer(
        // ExoPlayer's default keeps only 50 s buffered and tops it up in
        // small pieces, so the radio never rests while streaming. Filling up
        // to 10 minutes, and refilling only once it drops under 3, lets it
        // sleep for minutes at a time. ExoPlayer's byte cap (about 13 MB for
        // audio) still bounds memory for high-bitrate feeds.
        audioLoadConfiguration: const AudioLoadConfiguration(
          androidLoadControl: AndroidLoadControl(
            minBufferDuration: Duration(minutes: 3),
            maxBufferDuration: Duration(minutes: 10),
          ),
        ),
        // Offload sends the compressed audio to the phone's audio chip, so
        // the processor can sleep with the screen off. ExoPlayer uses it only
        // when the device supports the format, and here only when it can
        // also change speed while offloaded. The player's own silence
        // detector cannot run on offloaded audio; downloads skip silences
        // from their scan instead, which works either way.
        androidAudioOffloadPreferences: powerSavingAudio
            ? const AndroidAudioOffloadPreferences(
                audioOffloadMode: AndroidAudioOffloadMode.enabled,
                isSpeedChangeSupportRequired: true,
              )
            : null,
      ) {
    _ready = _configureAudioSession();
    _eventSubscription = _player.playbackEventStream.listen(
      _onPlaybackEvent,
      onError: (Object error, StackTrace stackTrace) {
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.error,
            errorMessage: '$error',
          ),
        );
      },
    );
    _indexSubscription = _player.currentIndexStream.listen(_broadcastItem);
    _durationSubscription = _player.durationStream.listen(_onDuration);
    _discontinuitySubscription = _player.positionDiscontinuityStream.listen(
      _onPositionDiscontinuity,
    );
    _errorSubscription = _player.errorStream.listen(_onPlayerError);
    _itemSubscription = mediaItem.listen((_) => unawaited(_applySilenceMode()));
    _playingSubscription = _player.playingStream.listen(
      (_) => _scheduleSilenceSkip(),
    );
    _speedSubscription = _player.speedStream.listen(
      (_) => _scheduleSilenceSkip(),
    );
  }

  final AudioPlayer _player;
  late final Future<void> _ready;
  StreamSubscription<PlaybackEvent>? _eventSubscription;
  StreamSubscription<int?>? _indexSubscription;
  StreamSubscription<Duration?>? _durationSubscription;
  StreamSubscription<PositionDiscontinuity>? _discontinuitySubscription;
  StreamSubscription<PlayerException>? _errorSubscription;
  final Set<int> _completedIndices = <int>{};
  ProcessingState _lastProcessingState = ProcessingState.idle;
  int _queueGeneration = 0;
  Timer? _sleepTimer;
  bool _sleepAtEpisodeEnd = false;

  StreamSubscription<MediaItem?>? _itemSubscription;
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<double>? _speedSubscription;
  bool _skipSilence = false;

  /// What the player's own detector was last set to.
  bool? _nativeSkipSilence;
  Object? _nativeSkipSilenceError;
  final Map<int, List<SilenceRange>> _silenceMaps = <int, List<SilenceRange>>{};

  /// The current item's silences, while they are being skipped.
  List<SilenceRange>? _activeSilences;
  Timer? _silenceTimer;
  SilenceRange? _lastSkipped;
  DateTime _lastSkippedAt = DateTime.fromMillisecondsSinceEpoch(0);
  Map<String, dynamic>? _lastSilenceReport;

  static bool get _nativeSilenceSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const systemActions = <MediaAction>{
    MediaAction.seek,
    MediaAction.seekForward,
    MediaAction.seekBackward,
  };

  static List<MediaControl> notificationControls({required bool playing}) =>
      <MediaControl>[
        MediaControl.rewind,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.fastForward,
      ];

  Future<void> _configureAudioSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.speech());
  }

  /// Queue updates started and not yet finished. While any is, the
  /// player's index is about a playlist part-way between the old queue and
  /// the new one, so it cannot name an episode: removing an item ahead of the
  /// playing one shifts the index onto another episode until the insert
  /// that follows shifts it back. Published as a track change, that sent the
  /// listener's controller to the other episode's position and then saved
  /// the playing episode's position over it.
  int _queueUpdates = 0;

  /// Queue updates run one at a time: two interleaved edits of the
  /// player's sources leave it on the wrong item.
  Future<void> _queueChain = Future<void>.value();

  @override
  Future<void> updateQueue(List<MediaItem> queue) {
    _queueUpdates++;
    final run = _queueChain.then((_) => _updateQueue(queue));
    _queueChain = run.catchError((Object _) {});
    return run.whenComplete(() {
      // Whatever the player settled on, once, against the queue it now has.
      if (--_queueUpdates == 0) _broadcastItem();
    });
  }

  Future<void> _updateQueue(List<MediaItem> queue) async {
    final activeItem = mediaItem.value;
    final activePosition = _player.position;
    final wasPlaying = _player.playing;
    _audioTrace(
      'updateQueue size=${queue.length} active=${activeItem?.id} '
      'nativePosition=${activePosition.inMilliseconds}ms playing=$wasPlaying',
    );
    _queueGeneration++;
    _completedIndices.clear();
    final newQueue = List<MediaItem>.unmodifiable(queue);
    this.queue.add(newQueue);
    if (newQueue.isEmpty) {
      _loadedQueue = newQueue;
      await _player.stop();
      await _player.clearAudioSources();
      mediaItem.add(null);
      _broadcastState(_player.playbackEvent);
      return;
    }

    final previousQueue = _loadedQueue;
    _loadedQueue = newQueue;
    final activeId = activeItem?.id;
    if (activeId != null &&
        _player.audioSources.length == previousQueue.length &&
        canEditInPlace(previousQueue, newQueue, activeId)) {
      try {
        await _editInPlace(previousQueue, newQueue);
        _broadcastState(_player.playbackEvent);
        return;
      } catch (error) {
        _audioTrace('editInPlace failed: $error; rebuilding');
      }
    }

    final sources = newQueue.map(_sourceFor).toList(growable: false);
    final preservedIndex = activeItem == null
        ? -1
        : newQueue.indexWhere((item) => item.id == activeItem.id);
    await _player.setAudioSources(
      sources,
      initialIndex: preservedIndex < 0 ? 0 : preservedIndex,
      initialPosition: preservedIndex < 0 ? Duration.zero : activePosition,
      preload: false,
    );
    _audioTrace(
      'sourcesSet index=${_player.currentIndex} '
      'nativePosition=${_player.position.inMilliseconds}ms '
      'preservedIndex=$preservedIndex',
    );
    if (preservedIndex >= 0) {
      mediaItem.add(newQueue[preservedIndex]);
      if (wasPlaying) unawaited(_player.play());
    } else {
      mediaItem.add(null);
    }
    _broadcastState(_player.playbackEvent);
  }

  /// The queue as loaded into the player, for in-place edits.
  List<MediaItem> _loadedQueue = const <MediaItem>[];

  static AudioSource _sourceFor(MediaItem item) {
    final audioUrl = item.extras?[audioUrlExtra] as String? ?? '';
    final uri = Uri.tryParse(audioUrl);
    if (uri == null || !uri.hasScheme) {
      throw ArgumentError.value(audioUrl, audioUrlExtra, 'Invalid audio URL');
    }
    return AudioSource.uri(uri, tag: item);
  }

  /// Whether [next] can be reached from [previous] by adding, removing and
  /// moving items, leaving the playing item's source alone. Rebuilding every
  /// source instead interrupts playback, and on Android drops the media
  /// notification while paused.
  @visibleForTesting
  static bool canEditInPlace(
    List<MediaItem> previous,
    List<MediaItem> next,
    String activeId,
  ) {
    if (previous.isEmpty) return false;
    final previousUrls = <String, String?>{};
    for (final item in previous) {
      if (previousUrls.containsKey(item.id)) return false;
      previousUrls[item.id] = item.extras?[audioUrlExtra] as String?;
    }
    final nextIds = <String>{};
    for (final item in next) {
      if (!nextIds.add(item.id)) return false;
      if (previousUrls.containsKey(item.id) &&
          previousUrls[item.id] != item.extras?[audioUrlExtra]) {
        return false; // A download finished or the URL changed.
      }
    }
    return previousUrls.containsKey(activeId) && nextIds.contains(activeId);
  }

  Future<void> _editInPlace(
    List<MediaItem> previous,
    List<MediaItem> next,
  ) async {
    final byId = {for (final item in next) item.id: item};
    for (final edit in planQueueEdits(
      [for (final item in previous) item.id],
      [for (final item in next) item.id],
    )) {
      switch (edit) {
        case QueueRemove(:final index):
          await _player.removeAudioSourceAt(index);
        case QueueMove(:final from, :final to):
          await _player.moveAudioSource(from, to);
        case QueueInsert(:final index, :final id):
          await _player.insertAudioSource(index, _sourceFor(byId[id]!));
      }
    }
    _audioTrace('queueEditedInPlace index=${_player.currentIndex}');
  }

  /// The removals, moves and inserts, applied in order, that turn the
  /// [previous] ids into the [next] ones.
  @visibleForTesting
  static List<QueueEdit> planQueueEdits(
    List<String> previous,
    List<String> next,
  ) {
    final edits = <QueueEdit>[];
    final working = List<String>.of(previous);
    final nextIds = next.toSet();
    for (var index = working.length - 1; index >= 0; index--) {
      if (!nextIds.contains(working[index])) {
        edits.add(QueueRemove(index));
        working.removeAt(index);
      }
    }
    for (var target = 0; target < next.length; target++) {
      final id = next[target];
      if (target < working.length && working[target] == id) continue;
      final from = working.indexOf(id);
      if (from >= 0) {
        edits.add(QueueMove(from, target));
        working.insert(target, working.removeAt(from));
      } else {
        edits.add(QueueInsert(target, id));
        working.insert(target, id);
      }
    }
    return edits;
  }

  @override
  Future<void> playMediaItem(MediaItem mediaItem) async {
    var index = queue.value.indexWhere((queued) => queued.id == mediaItem.id);
    if (index < 0) {
      await updateQueue(<MediaItem>[mediaItem]);
      index = 0;
    }
    await skipToQueueItem(index);
    unawaited(play());
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    final items = queue.value;
    if (index < 0 || index >= items.length) return;
    _audioTrace(
      'skipToQueueItem index=$index '
      'before=${_player.position.inMilliseconds}ms',
    );
    await _player.seek(Duration.zero, index: index);
    _audioTrace(
      'skipToQueueItem complete index=${_player.currentIndex} '
      'after=${_player.position.inMilliseconds}ms',
    );
    mediaItem.add(items[index]);
    _broadcastState(_player.playbackEvent);
  }

  @override
  Future<void> skipToNext() async {
    final index = _player.currentIndex;
    if (index == null || index + 1 >= queue.value.length) return;
    await skipToQueueItem(index + 1);
  }

  @override
  Future<void> skipToPrevious() async {
    final index = _player.currentIndex;
    if (index == null) return;
    if (_player.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    if (index > 0) await skipToQueueItem(index - 1);
  }

  @override
  Future<void> play() async {
    await _ready;
    _audioTrace(
      'play index=${_player.currentIndex} '
      'position=${_player.position.inMilliseconds}ms',
    );
    await _player.play();
  }

  @override
  Future<void> prepare() async {
    await _ready;
    _audioTrace(
      'prepare state=${_player.processingState.name} '
      'index=${_player.currentIndex} position=${_player.position.inMilliseconds}ms',
    );
    if (_player.processingState == ProcessingState.idle) {
      await _player.load();
    }
    _audioTrace(
      'prepare complete state=${_player.processingState.name} '
      'index=${_player.currentIndex} position=${_player.position.inMilliseconds}ms',
    );
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) async {
    _audioTrace(
      'seek requested=${position.inMilliseconds}ms '
      'index=${_player.currentIndex} before=${_player.position.inMilliseconds}ms',
    );
    await _player.seek(position);
    _audioTrace(
      'seek complete requested=${position.inMilliseconds}ms '
      'index=${_player.currentIndex} after=${_player.position.inMilliseconds}ms',
    );
  }

  @override
  Future<void> fastForward() =>
      seek(_boundedPosition(_player.position + const Duration(seconds: 30)));

  @override
  Future<void> rewind() =>
      seek(_boundedPosition(_player.position - const Duration(seconds: 15)));

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    switch (name) {
      case setSkipSilenceAction:
        _skipSilence = '${extras?['strength'] ?? 'off'}' != 'off';
        return _applySilenceMode();
      case setSilenceMapAction:
        final episodeId = extras?['episodeId'];
        final ranges = extras?['ranges'];
        if (episodeId is! int || ranges is! List) return null;
        _silenceMaps[episodeId] = SilenceMap.fromFlatList(ranges);
        return _applySilenceMode();
      case setSleepTimerAction:
        _sleepTimer?.cancel();
        _sleepTimer = null;
        _sleepAtEpisodeEnd = extras?['endOfEpisode'] == true;
        final seconds = extras?['seconds'] as int?;
        if (seconds != null && seconds > 0) {
          _sleepAtEpisodeEnd = false;
          _sleepTimer = Timer(Duration(seconds: seconds), _expireSleepTimer);
        }
        return null;
      default:
        return super.customAction(name, extras);
    }
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  Duration _boundedPosition(Duration position) {
    if (position < Duration.zero) return Duration.zero;
    final duration = _player.duration;
    if (duration != null && position > duration) return duration;
    return position;
  }

  /// Feeds often omit or misstate an episode's length; once the media has
  /// loaded, its real length replaces it, for the seek bar here and on the
  /// lock screen.
  void _onDuration(Duration? duration) {
    // The index and duration of one playback event belong together;
    // `currentIndex` can already name the next item while the duration
    // still describes the previous one, which wrote it to the wrong episode.
    final event = _player.playbackEvent;
    if (event.duration != duration) return;
    final index = event.currentIndex;
    final items = queue.value;
    if (duration == null ||
        duration <= Duration.zero ||
        index == null ||
        index < 0 ||
        index >= items.length ||
        items[index].duration == duration) {
      return;
    }
    final updated = items[index].copyWith(duration: duration);
    final next = List<MediaItem>.of(items)..[index] = updated;
    queue.add(List<MediaItem>.unmodifiable(next));
    if (mediaItem.value?.id == updated.id) mediaItem.add(updated);
  }

  /// Publishes the item the player is on now. The index an event carries
  /// may be from part-way through a queue update and arrive after it, so
  /// the player is asked again rather than trusted.
  void _broadcastItem([int? _]) {
    if (_queueUpdates > 0) return;
    final index = _player.currentIndex;
    final items = queue.value;
    if (index == null || index < 0 || index >= items.length) return;
    final item = items[index];
    // A repeat of the item already out is not a track change.
    if (mediaItem.value?.id == item.id) return;
    mediaItem.add(item);
  }

  /// Events from the player itself. Only a change into `completed`, at the
  /// end of the media, finishes an episode: [_broadcastState] is also called
  /// by hand after queue changes, when the player may still report the
  /// previous episode's `completed` state against the new queue's index.
  void _onPlaybackEvent(PlaybackEvent event) {
    final enteredCompleted =
        event.processingState == ProcessingState.completed &&
        _lastProcessingState != ProcessingState.completed;
    _lastProcessingState = event.processingState;
    if (enteredCompleted) _sleepIfAtEpisodeEnd();
    if (enteredCompleted &&
        reachedEnd(event.updatePosition, event.duration ?? _player.duration)) {
      _emitCompletion(event.currentIndex);
    }
    _broadcastState(event);
    _scheduleSilenceSkip();
  }

  /// Picks how silences are skipped in the current item, sets the player's
  /// detector to match, and reports the choice.
  Future<Map<String, dynamic>> _applySilenceMode() async {
    final item = mediaItem.value;
    final episodeId = item == null ? null : episodeIdForMediaItem(item);
    final silences = episodeId == null ? null : _silenceMaps[episodeId];
    final mode = silenceModeFor(
      enabled: _skipSilence,
      local: item != null && isLocalItem(item),
      hasMap: silences != null,
      nativeSupported: _nativeSilenceSupported,
    );
    _activeSilences = mode == SilenceMode.map ? silences : null;
    final wantNative = mode == SilenceMode.native;
    if (_nativeSkipSilence != wantNative) {
      try {
        await _player.setSkipSilenceEnabled(wantNative);
        _nativeSkipSilence = wantNative;
        _nativeSkipSilenceError = null;
      } catch (error) {
        _nativeSkipSilenceError = error;
      }
    }
    _scheduleSilenceSkip();
    final report = <String, dynamic>{
      playbackEventType: skipSilenceDiagnosticEvent,
      'mode': mode,
      episodeIdExtra: episodeId,
      if (wantNative && _nativeSkipSilenceError != null)
        'error': '$_nativeSkipSilenceError',
    };
    if (!mapEquals(report, _lastSilenceReport)) {
      _lastSilenceReport = report;
      customEvent.add(report);
    }
    return report;
  }

  @visibleForTesting
  static String silenceModeFor({
    required bool enabled,
    required bool local,
    required bool hasMap,
    required bool nativeSupported,
  }) {
    if (!enabled) return SilenceMode.off;
    if (local && hasMap) return SilenceMode.map;
    // A stream, or a download not scanned yet.
    return nativeSupported ? SilenceMode.native : SilenceMode.unavailable;
  }

  static bool isLocalItem(MediaItem item) =>
      '${item.extras?[audioUrlExtra] ?? ''}'.startsWith('file:');

  /// The first silence that has not ended by [positionMs], or null.
  @visibleForTesting
  static SilenceRange? nextSilence(List<SilenceRange> ranges, int positionMs) {
    var low = 0;
    var high = ranges.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      // Within the last 50 ms of a silence there is nothing left to skip.
      if (ranges[middle].endMs <= positionMs + 50) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low < ranges.length ? ranges[low] : null;
  }

  /// Sleeps until the next silence starts, then jumps over it. One timer
  /// per silence: nothing polls the position.
  void _scheduleSilenceSkip() {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    final ranges = _activeSilences;
    if (ranges == null ||
        ranges.isEmpty ||
        !_player.playing ||
        _player.processingState != ProcessingState.ready) {
      return;
    }
    final positionMs = _player.position.inMilliseconds;
    final next = nextSilence(ranges, positionMs);
    if (next == null) return;
    // Timers and the reported position can be a few milliseconds off.
    if (next.startMs <= positionMs + 40) {
      final now = DateTime.now();
      // A seek that did not move the player must not be retried in a loop.
      if (next == _lastSkipped &&
          now.difference(_lastSkippedAt) < const Duration(seconds: 1)) {
        return;
      }
      _lastSkipped = next;
      _lastSkippedAt = now;
      unawaited(_player.seek(Duration(milliseconds: next.endMs)));
      return;
    }
    final speed = _player.speed > 0 ? _player.speed : 1.0;
    _silenceTimer = Timer(
      Duration(milliseconds: ((next.startMs - positionMs) / speed).round()),
      _scheduleSilenceSkip,
    );
  }

  /// Whether [position] is at the end of media lasting [duration]. Unknown
  /// lengths never count: playback that has not loaded has not finished.
  @visibleForTesting
  static bool reachedEnd(Duration position, Duration? duration) =>
      duration != null &&
      duration > Duration.zero &&
      position >= duration - const Duration(seconds: 30);

  void _broadcastState(PlaybackEvent event) {
    playbackState.add(
      PlaybackState(
        controls: notificationControls(playing: _player.playing),
        systemActions: systemActions,
        androidCompactActionIndices: const <int>[0, 1, 2],
        processingState: switch (event.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: _player.playing,
        updatePosition: event.updatePosition,
        bufferedPosition: event.bufferedPosition,
        speed: _player.speed,
        queueIndex: event.currentIndex,
        errorCode: event.errorCode,
        errorMessage: event.errorMessage,
      ),
    );
  }

  void _onPositionDiscontinuity(PositionDiscontinuity discontinuity) {
    if (discontinuity.reason != PositionDiscontinuityReason.autoAdvance) return;
    // The previous item played to its end, whatever its known length.
    _sleepIfAtEpisodeEnd();
    final previous = discontinuity.previousEvent;
    // The event is a snapshot from when it was sent; playback has moved on.
    final elapsed = DateTime.now().difference(previous.updateTime);
    final reached =
        previous.updatePosition +
        Duration(
          microseconds: (elapsed.inMicroseconds * _player.speed).round(),
        );
    if (!reachedEnd(reached, previous.duration)) return;
    _emitCompletion(previous.currentIndex);
  }

  void _emitCompletion(int? index) {
    final items = queue.value;
    if (index == null ||
        index < 0 ||
        index >= items.length ||
        !_completedIndices.add(index)) {
      return;
    }
    customEvent.add(<String, dynamic>{
      playbackEventType: playbackCompletionEvent,
      'eventId': '$_queueGeneration:$index',
      episodeIdExtra: episodeIdForMediaItem(items[index]),
    });
  }

  /// "Sleep at end of episode": an item just ended by playing out. Not tied
  /// to the completion event, which needs a known length and fires once per
  /// item, so an episode listened to again would play on.
  void _sleepIfAtEpisodeEnd() {
    if (_sleepAtEpisodeEnd) unawaited(_expireSleepTimer());
  }

  Future<void> _expireSleepTimer() async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepAtEpisodeEnd = false;
    await _player.pause();
    customEvent.add(const <String, dynamic>{
      playbackEventType: sleepTimerExpiredEvent,
    });
  }

  void _onPlayerError(PlayerException error) {
    final index = error.index ?? _player.currentIndex;
    final items = queue.value;
    final episodeId = index != null && index >= 0 && index < items.length
        ? episodeIdForMediaItem(items[index])
        : null;
    final willSkip = _player.hasNext;
    customEvent.add(<String, dynamic>{
      playbackEventType: playbackErrorEvent,
      episodeIdExtra: episodeId,
      'willSkip': willSkip,
    });
    unawaited(_recoverFromError(willSkip: willSkip));
  }

  Future<void> _recoverFromError({required bool willSkip}) async {
    try {
      if (willSkip) {
        await skipToNext();
      } else {
        await _player.pause();
      }
    } catch (_) {
      await _player.pause();
    }
  }

  Future<void> disposeHandler() async {
    _sleepTimer?.cancel();
    _silenceTimer?.cancel();
    await _itemSubscription?.cancel();
    await _playingSubscription?.cancel();
    await _speedSubscription?.cancel();
    await _eventSubscription?.cancel();
    await _indexSubscription?.cancel();
    await _durationSubscription?.cancel();
    await _discontinuitySubscription?.cancel();
    await _errorSubscription?.cancel();
    await _player.dispose();
  }
}

void _audioTrace(String message) {
  if (kDebugMode) debugPrint('[PodpinePlayback][audio] $message');
}

/// One step of an in-place queue edit; see [PodpineAudioHandler.planQueueEdits].
sealed class QueueEdit {
  const QueueEdit();
}

class QueueRemove extends QueueEdit {
  const QueueRemove(this.index);
  final int index;
  @override
  String toString() => 'remove $index';
}

class QueueMove extends QueueEdit {
  const QueueMove(this.from, this.to);
  final int from;
  final int to;
  @override
  String toString() => 'move $from>$to';
}

class QueueInsert extends QueueEdit {
  const QueueInsert(this.index, this.id);
  final int index;
  final String id;
  @override
  String toString() => 'insert $id@$index';
}
