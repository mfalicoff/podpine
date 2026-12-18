import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/core/database/app_database.dart';
import 'package:podpine/features/player/player_controller.dart';
import 'package:podpine/features/player/playback_options.dart';
import 'package:podpine/features/player/audio_level_scanner.dart';
import 'package:podpine/features/player/podpine_audio_handler.dart';
import 'package:podpine/features/player/silence_map.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('episode metadata includes now-playing artwork and audio identity', () {
    final episode = _episode(1, title: 'A useful episode');

    final item = mediaItemForEpisode(episode);

    expect(item.title, 'A useful episode');
    expect(item.album, 'Test Cast');
    expect(item.artist, 'Test Cast');
    expect(item.artUri, Uri.parse('https://example.test/artwork.png'));
    expect(item.duration, const Duration(minutes: 2));
    expect(item.extras?[audioUrlExtra], episode.audioUrl);
    expect(episodeIdForMediaItem(item), episode.id);
  });

  test('controller prefers a completed local download for playback', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'Offline episode');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    await database.upsertDownloadJob(
      DownloadJobRowsCompanion.insert(
        episodeId: const Value(1),
        sourceUrl: episode.audioUrl,
        filePath: '/downloads/offline.mp3',
        partialPath: '/downloads/offline.mp3.part',
        state: 'completed',
        bytesDownloaded: const Value(4),
        totalBytes: const Value(4),
        createdAt: DateTime.utc(2026, 8, 10),
        updatedAt: DateTime.utc(2026, 8, 10),
      ),
    );
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode(episode);

    expect(
      handler.receivedQueue.single.extras?[audioUrlExtra],
      Uri.file('/downloads/offline.mp3').toString(),
    );
  });

  test(
    'active playback switches to a completed download at the same position',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      final handler = _RecordingAudioHandler();
      final episode = _episode(1, title: 'Downloading episode');
      await database.into(database.podcastRows).insert(_podcast);
      await database.into(database.episodeRows).insert(episode);
      final controller = PlayerController(
        database,
        handler,
        (_, _) async {},
        (_, _) async {},
      );
      addTearDown(() {
        controller.dispose();
        return database.close();
      });

      await controller.playEpisode(episode);
      handler.playbackState.add(
        PlaybackState(
          processingState: AudioProcessingState.ready,
          playing: true,
          updatePosition: const Duration(seconds: 42),
        ),
      );
      await pumpEventQueue();
      expect(handler.queueUpdates, hasLength(1));
      expect(
        handler.receivedQueue.single.extras?[audioUrlExtra],
        episode.audioUrl,
      );

      await database.upsertDownloadJob(
        DownloadJobRowsCompanion.insert(
          episodeId: const Value(1),
          sourceUrl: episode.audioUrl,
          filePath: '/downloads/completed.mp3',
          partialPath: '/downloads/completed.mp3.part',
          state: 'completed',
          bytesDownloaded: const Value(4),
          totalBytes: const Value(4),
          createdAt: DateTime.utc(2026, 8, 10),
          updatedAt: DateTime.utc(2026, 8, 10),
        ),
      );
      controller.syncDownloadJobs(await database.downloadJobs());
      await pumpEventQueue(times: 50);

      expect(handler.queueUpdates, hasLength(2));
      expect(handler.receivedQueue, hasLength(1));
      expect(
        handler.receivedQueue.single.extras?[audioUrlExtra],
        Uri.file('/downloads/completed.mp3').toString(),
      );
      expect(controller.current?.id, episode.id);
      expect(
        (controller.position - const Duration(seconds: 42)).abs(),
        lessThan(const Duration(milliseconds: 50)),
      );
      expect(controller.isPlaying, isTrue);
    },
  );

  test('system controls expose podcast skip and seek actions', () {
    final pausedActions = PodpineAudioHandler.notificationControls(
      playing: false,
    ).map((control) => control.action);
    final playingActions = PodpineAudioHandler.notificationControls(
      playing: true,
    ).map((control) => control.action);

    expect(
      pausedActions,
      containsAll(<MediaAction>[
        MediaAction.rewind,
        MediaAction.play,
        MediaAction.fastForward,
      ]),
    );
    expect(pausedActions, isNot(contains(MediaAction.skipToNext)));
    expect(pausedActions, isNot(contains(MediaAction.skipToPrevious)));
    expect(playingActions, contains(MediaAction.pause));
    expect(
      PodpineAudioHandler.systemActions,
      containsAll(<MediaAction>[
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      ]),
    );
  });

  test('controller sends a queue and routes playback commands', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final positions = <String>[];
    final completed = <int>[];
    final first = _episode(1, title: 'First');
    final second = _episode(2, title: 'Second');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(first);
    await database.into(database.episodeRows).insert(second);
    await database.addToQueue(second.id);

    final controller = PlayerController(
      database,
      handler,
      (episode, position) async {
        positions.add('${episode.id}:${position.inSeconds}');
      },
      (episode, value) async {
        if (value) completed.add(episode.id);
      },
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode(first);

    expect(handler.receivedQueue.map(episodeIdForMediaItem), <int?>[1, 2]);
    expect(handler.selectedIndices, <int>[0]);
    expect(handler.playCalls, 1);
    expect(controller.current?.id, 1);

    await controller.seek(const Duration(seconds: 42));
    await controller.toggle();
    await controller.previous();
    await controller.next();

    expect(handler.seeks, contains(const Duration(seconds: 42)));
    expect(handler.pauseCalls, 1);
    expect(handler.previousCalls, 1);
    expect(handler.nextCalls, 1);
    expect(positions, contains('1:42'));

    handler.playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.ready,
        playing: true,
        queueIndex: 1,
        updatePosition: const Duration(seconds: 5),
      ),
    );
    handler.mediaItem.add(handler.receivedQueue[1]);
    await pumpEventQueue();

    expect(controller.current?.id, 2);
    // The advanced-to episode resumes where it was left (12 s), not 0:05.
    expect(handler.seeks.last, const Duration(seconds: 12));
    expect(controller.isPlaying, isTrue);
  });

  test(
    'auto-advance resumes the next episode and keeps both positions',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      final handler = _RecordingAudioHandler();
      final first = _episode(
        1,
        title: 'First',
      ).copyWith(durationSeconds: 3600, positionSeconds: 0);
      final second = _episode(
        2,
        title: 'Second',
      ).copyWith(durationSeconds: 3600, positionSeconds: 1200);
      await database.into(database.podcastRows).insert(_podcast);
      await database.into(database.episodeRows).insert(first);
      await database.into(database.episodeRows).insert(second);
      await database.addToQueue(first.id);
      await database.addToQueue(second.id);
      final saved = <String>[];
      final controller = PlayerController(
        database,
        handler,
        (episode, position) async =>
            saved.add('${episode.id}:${position.inSeconds}'),
        (_, _) async {},
      );
      addTearDown(() {
        controller.dispose();
        return database.close();
      });
      await controller.playEpisode(first);
      handler.playbackState.add(
        handler.playbackState.value.copyWith(
          queueIndex: 0,
          updatePosition: const Duration(minutes: 40),
          processingState: AudioProcessingState.ready,
          playing: true,
          speed: 0,
        ),
      );
      await pumpEventQueue();
      saved.clear();

      // The player skips (an error, or headset "next"): the new index and a
      // zero position arrive before the new media item.
      handler.playbackState.add(
        handler.playbackState.value.copyWith(
          queueIndex: 1,
          updatePosition: Duration.zero,
        ),
      );
      await pumpEventQueue();
      controller.tickForTest();
      await pumpEventQueue();
      handler.mediaItem.add(handler.receivedQueue[1]);
      await pumpEventQueue();

      // The first episode is saved where it was, never at the next one's 0:00.
      expect(saved, isNotEmpty);
      expect(saved, everyElement('1:2400'));
      expect(handler.seeks.last, const Duration(seconds: 1200));
      expect(controller.position, const Duration(seconds: 1200));

      // Until the seek lands, 0:15 into the new item is never saved.
      handler.playbackState.add(
        handler.playbackState.value.copyWith(
          updatePosition: const Duration(seconds: 15),
        ),
      );
      await pumpEventQueue();
      await controller.flushPosition();
      expect(saved.where((entry) => entry.startsWith('2:')), isEmpty);
    },
  );

  test('a seek from the lock screen is saved as a seek', () async {
    PlayerController.ownSeekWindow = Duration.zero;
    addTearDown(
      () => PlayerController.ownSeekWindow = const Duration(seconds: 2),
    );
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(
      1,
      title: 'Long',
    ).copyWith(durationSeconds: 3600, positionSeconds: 0);
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    final seeks = <int>[];
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
      recordSeek: (_, position) async => seeks.add(position.inSeconds),
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });
    await controller.playEpisode(episode);
    handler.playbackState.add(
      handler.playbackState.value.copyWith(
        queueIndex: 0,
        processingState: AudioProcessingState.ready,
        playing: true,
        updatePosition: const Duration(minutes: 30),
        speed: 1,
      ),
    );
    await pumpEventQueue();
    // Steady playback is not a seek.
    handler.playbackState.add(
      handler.playbackState.value.copyWith(
        updatePosition: const Duration(minutes: 30),
      ),
    );
    await pumpEventQueue();
    seeks.clear();

    // The listener drags the lock-screen scrubber back ten minutes.
    handler.playbackState.add(
      handler.playbackState.value.copyWith(
        updatePosition: const Duration(minutes: 20),
      ),
    );
    await pumpEventQueue();

    expect(seeks, [1200]);
  });

  test('Play on the episode already playing keeps it playing', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'Playing');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });
    await controller.playEpisode(episode);
    expect(controller.isPlaying, isTrue);

    await controller.playEpisode(episode);

    expect(controller.isPlaying, isTrue);
  });

  test('a finished episode plays again from the start', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(
      1,
      title: 'Done',
    ).copyWith(durationSeconds: 3600, positionSeconds: 3590);
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode(episode);

    expect(handler.seeks.last, Duration.zero);
    expect(controller.position, Duration.zero);
  });

  test('a second play while the first is loading wins', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final first = _episode(1, title: 'First');
    final second = _episode(2, title: 'Second');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(first);
    await database.into(database.episodeRows).insert(second);
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await Future.wait([
      controller.playEpisode(first),
      controller.playEpisode(second),
    ]);

    expect(controller.current?.id, 2);
    expect(controller.loading, isFalse);
    expect(controller.isPlaying, isTrue);
    expect(handler.receivedQueue.first.id, 'podpine:episode:2');
  });

  test(
    'resuming a paused episode picks up progress synced meanwhile',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      final handler = _RecordingAudioHandler();
      final episode = _episode(
        1,
        title: 'Shared',
      ).copyWith(durationSeconds: 3600, positionSeconds: 600);
      await database.into(database.podcastRows).insert(_podcast);
      await database.into(database.episodeRows).insert(episode);
      final controller = PlayerController(
        database,
        handler,
        (_, _) async {},
        (_, _) async {},
      );
      addTearDown(() {
        controller.dispose();
        return database.close();
      });
      await controller.playEpisode(episode);
      await controller.toggle(); // pause at 10:00
      expect(controller.isPlaying, isFalse);

      // Another device listened on to 30:00; a sync wrote it here.
      await database.setPosition(1, const Duration(minutes: 30));
      await controller.toggle();

      expect(handler.seeks.last, const Duration(minutes: 30));
      expect(controller.position, const Duration(minutes: 30));
    },
  );

  test('queue setup cannot reset an episode resume position', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler(resetPositionWhileSelecting: true);
    final episode = _episode(1, title: 'Resume me');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    await database.addToQueue(episode.id);
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode(episode);

    expect(handler.prepareCalls, 1);
    expect(handler.seeks.last, const Duration(seconds: 12));
    expect(controller.position, const Duration(seconds: 12));
  });

  test('a dropped resume seek is retried and never saved over', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler(dropSeeks: 1);
    final episode = _episode(
      1,
      title: 'Long one',
    ).copyWith(durationSeconds: 3600, positionSeconds: 1800);
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    final saved = <Duration>[];
    final controller = PlayerController(
      database,
      handler,
      (_, position) async => saved.add(position),
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode(episode);
    // The platform ignored the seek and started from the top.
    handler.playbackState.add(
      handler.playbackState.value.copyWith(
        updatePosition: const Duration(seconds: 15),
        processingState: AudioProcessingState.ready,
        playing: true,
      ),
    );
    await pumpEventQueue();
    controller.tickForTest();
    await controller.flushPosition();

    expect(handler.seeks, [
      const Duration(seconds: 1800),
      const Duration(seconds: 1800),
    ]);
    expect(saved.where((position) => position.inSeconds < 1795), isEmpty);

    handler.playbackState.add(
      handler.playbackState.value.copyWith(
        updatePosition: const Duration(seconds: 1810),
      ),
    );
    await pumpEventQueue();
    controller.tickForTest();
    await controller.flushPosition();
    expect(saved.last.inSeconds, greaterThanOrEqualTo(1810));
  });

  test('the last unfinished episode is restored paused at launch', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    await database.into(database.podcastRows).insert(_podcast);
    await database
        .into(database.episodeRows)
        .insert(_episode(1, title: 'Older'));
    await database
        .into(database.episodeRows)
        .insert(_episode(2, title: 'Halfway').copyWith(positionSeconds: 75));
    await database.setPosition(
      1,
      const Duration(seconds: 30),
      playbackUpdatedAt: DateTime.utc(2026, 12, 1),
    );
    await database.setPosition(
      2,
      const Duration(seconds: 75),
      playbackUpdatedAt: DateTime.utc(2026, 12, 2),
    );
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.ready;
    expect(controller.current?.title, 'Halfway');
    expect(controller.position, const Duration(seconds: 75));
    expect(controller.isPlaying, isFalse);
    expect(handler.queueUpdates, isEmpty);

    // A playback-state event from the idle handler must not rewind it.
    handler.playbackState.add(PlaybackState());
    await pumpEventQueue();
    expect(controller.position, const Duration(seconds: 75));

    await controller.toggle();
    expect(handler.seeks.last, const Duration(seconds: 75));
    expect(handler.playCalls, 1);
  });

  group('following another device', () {
    Future<(AppDatabase, _RecordingAudioHandler, PlayerController)>
    playFirst() async {
      final database = AppDatabase(NativeDatabase.memory());
      final handler = _RecordingAudioHandler();
      await database.into(database.podcastRows).insert(_podcast);
      await database
          .into(database.episodeRows)
          .insert(_episode(1, title: 'Here').copyWith(durationSeconds: 3600));
      await database
          .into(database.episodeRows)
          .insert(_episode(2, title: 'There').copyWith(durationSeconds: 3600));
      final controller = PlayerController(
        database,
        handler,
        (episode, position) => database.setPosition(
          episode.id,
          position,
          playbackUpdatedAt: DateTime.utc(2026, 12, 1),
        ),
        (_, _) async {},
      );
      addTearDown(() {
        controller.dispose();
        return database.close();
      });
      await controller.playEpisode((await database.episodeById(1))!);
      return (database, handler, controller);
    }

    Future<void> playedElsewhere(AppDatabase database) async {
      await (database.update(database.episodeRows)
            ..where((row) => row.id.equals(1)))
          .write(const EpisodeRowsCompanion(completed: Value(true)));
      await database.setPosition(
        2,
        const Duration(seconds: 600),
        playbackUpdatedAt: DateTime.utc(2026, 12, 2),
      );
    }

    test('a paused player moves to the episode played since', () async {
      final (database, handler, controller) = await playFirst();
      await controller.toggle(); // Pause.
      await playedElsewhere(database);

      await controller.followLatestPlayback();

      expect(controller.current?.id, 2);
      expect(controller.position, const Duration(seconds: 600));
      expect(controller.isPlaying, isFalse);

      final plays = handler.playCalls;
      await controller.toggle();
      expect(handler.receivedQueue.first.id, 'podpine:episode:2');
      expect(handler.seeks.last, const Duration(seconds: 600));
      expect(handler.playCalls, plays + 1);
    });

    test('playback in progress is left alone', () async {
      final (database, _, controller) = await playFirst();
      await playedElsewhere(database);

      await controller.followLatestPlayback();

      expect(controller.current?.id, 1);
      expect(controller.isPlaying, isTrue);
    });

    test('an episode played here more recently stays', () async {
      final (database, _, controller) = await playFirst();
      await controller.toggle();
      await database.setPosition(
        2,
        const Duration(seconds: 600),
        playbackUpdatedAt: DateTime.utc(2026, 11, 30),
      );

      await controller.followLatestPlayback();

      expect(controller.current?.id, 1);
    });
  });

  test('the position is saved on a timer, at any speed', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'Fast').copyWith(durationSeconds: 3600);
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    final saved = <Duration>[];
    final controller = PlayerController(
      database,
      handler,
      (_, position) async => saved.add(position),
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });
    await controller.playEpisode(episode);
    saved.clear();

    // 2× speed: playback seconds 31, 33… never land on a multiple of 15.
    handler.playbackState.add(
      handler.playbackState.value.copyWith(
        updatePosition: const Duration(seconds: 31),
        processingState: AudioProcessingState.ready,
        playing: true,
        speed: 0,
      ),
    );
    await pumpEventQueue();
    controller.tickForTest();
    await pumpEventQueue();

    expect(saved.single, const Duration(seconds: 31));
  });

  test('only playback at the end of the media counts as finished', () {
    const hour = Duration(hours: 1);
    expect(PodpineAudioHandler.reachedEnd(hour, hour), isTrue);
    expect(
      PodpineAudioHandler.reachedEnd(hour - const Duration(seconds: 20), hour),
      isTrue,
    );
    expect(
      PodpineAudioHandler.reachedEnd(const Duration(minutes: 3), hour),
      isFalse,
    );
    expect(PodpineAudioHandler.reachedEnd(Duration.zero, null), isFalse);
    expect(
      PodpineAudioHandler.reachedEnd(Duration.zero, Duration.zero),
      isFalse,
    );
  });

  test('starting a queued episode moves it to the top', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    await database.into(database.podcastRows).insert(_podcast);
    for (final id in [1, 2, 3]) {
      await database
          .into(database.episodeRows)
          .insert(_episode(id, title: '$id'));
      await database.addToQueue(id);
    }
    final moved = <int>[];
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
      moveToFrontOfQueue: (id) async {
        moved.add(id);
        final order = await database.queueEpisodeIds();
        await database.reorderQueue([id, ...order.where((e) => e != id)]);
      },
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode((await database.episodeById(3))!);

    expect(moved, [3]);
    expect(await database.queueEpisodeIds(), [3, 1, 2]);
    expect(handler.receivedQueue.map((item) => episodeIdForMediaItem(item)), [
      3,
      1,
      2,
    ]);
    expect(handler.selectedIndices.last, 0);
  });

  test('queue reordering preserves the active episode and position', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final first = _episode(1, title: 'First');
    final second = _episode(2, title: 'Second');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(first);
    await database.into(database.episodeRows).insert(second);
    await database.addToQueue(first.id);
    await database.addToQueue(second.id);
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode(first);
    await controller.seek(const Duration(seconds: 42));
    await database.reorderQueue([second.id, first.id]);
    await controller.syncQueue(await database.watchQueue().first);

    expect(handler.receivedQueue.map(episodeIdForMediaItem), <int?>[2, 1]);
    expect(handler.selectedIndices, [0]);
    expect(controller.current?.id, first.id);
    expect(
      (controller.position - const Duration(seconds: 42)).abs(),
      lessThan(const Duration(milliseconds: 50)),
    );
  });

  test(
    'completion advances and marks the finished episode exactly once',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      final handler = _RecordingAudioHandler();
      final positions = <String>[];
      final completed = <int>[];
      final first = _episode(1, title: 'First');
      final second = _episode(2, title: 'Second');
      await database.into(database.podcastRows).insert(_podcast);
      await database.into(database.episodeRows).insert(first);
      await database.into(database.episodeRows).insert(second);
      await database.addToQueue(first.id);
      await database.addToQueue(second.id);

      final controller = PlayerController(
        database,
        handler,
        (episode, position) async {
          positions.add('${episode.id}:${position.inSeconds}');
        },
        (episode, value) async {
          if (value) completed.add(episode.id);
        },
      );
      addTearDown(() {
        controller.dispose();
        return database.close();
      });

      await controller.playEpisode(first);
      const completion = <String, dynamic>{
        playbackEventType: playbackCompletionEvent,
        'eventId': '1:0',
        episodeIdExtra: 1,
      };
      handler.customEvent.add(completion);
      handler.customEvent.add(completion);
      handler.mediaItem.add(handler.receivedQueue[1]);
      await pumpEventQueue();

      expect(completed, <int>[1]);
      expect(positions, contains('1:120'));
      expect(controller.current?.id, 2);
    },
  );

  test(
    'background and interruption pause flush the current position',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      final handler = _RecordingAudioHandler();
      final positions = <String>[];
      final episode = _episode(1, title: 'First');
      await database.into(database.podcastRows).insert(_podcast);
      await database.into(database.episodeRows).insert(episode);

      final controller = PlayerController(database, handler, (
        episode,
        position,
      ) async {
        positions.add('${episode.id}:${position.inSeconds}');
      }, (_, _) async {});
      addTearDown(() {
        controller.dispose();
        return database.close();
      });

      await controller.playEpisode(episode);
      handler.playbackState.add(
        PlaybackState(
          processingState: AudioProcessingState.ready,
          playing: true,
          updatePosition: const Duration(seconds: 31),
        ),
      );
      await pumpEventQueue();
      controller.didChangeAppLifecycleState(AppLifecycleState.paused);
      await pumpEventQueue();
      expect(positions, contains('1:31'));

      handler.playbackState.add(
        PlaybackState(
          processingState: AudioProcessingState.ready,
          playing: false,
          updatePosition: const Duration(seconds: 47),
        ),
      );
      await pumpEventQueue();
      expect(positions, contains('1:47'));
    },
  );

  test('playback errors expose skip and retry states', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'First');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);

    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });
    await controller.playEpisode(episode);

    handler.customEvent.add(const <String, dynamic>{
      playbackEventType: playbackErrorEvent,
      episodeIdExtra: 1,
      'willSkip': true,
    });
    await pumpEventQueue();
    expect(controller.error, contains('Skipped'));
    expect(controller.errorCanRetry, isFalse);

    handler.customEvent.add(const <String, dynamic>{
      playbackEventType: playbackErrorEvent,
      episodeIdExtra: 1,
      'willSkip': false,
    });
    await pumpEventQueue();
    expect(controller.error, contains('try again'));
    expect(controller.errorCanRetry, isTrue);
  });

  test('effective podcast settings are applied before playback', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'First');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    await database.setGlobalPlaybackPreferences(
      const PlaybackPreferences(
        speed: 1.25,
        skipSilence: SkipSilenceStrength.off,
      ),
    );
    await database.setPodcastPlaybackOverride(
      episode.podcastId,
      const PodcastPlaybackOverride(
        speed: 1.75,
        skipSilence: SkipSilenceStrength.enabled,
      ),
    );

    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode(episode);
    await pumpEventQueue();

    expect(controller.speed, 1.75);
    expect(controller.skipSilence, SkipSilenceStrength.enabled);
    expect(controller.hasPodcastSpeedOverride, isTrue);
    expect(handler.speedCalls, contains(1.75));
    expect(handler.customActions, contains('setSkipSilence:enabled'));
    expect(
      handler.commands.indexOf('speed:1.75'),
      lessThan(handler.commands.indexOf('play')),
    );
    expect(
      handler.commands.indexOf('setSkipSilence:enabled'),
      lessThan(handler.commands.indexOf('play')),
    );
  });

  test('global and podcast preferences persist independently', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'First');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });
    await controller.playEpisode(episode);

    await controller.setSpeed(1.4);
    await controller.setSkipSilence(SkipSilenceStrength.enabled);
    await controller.setSpeed(2.05, forPodcast: true);
    await controller.setSkipSilence(SkipSilenceStrength.off, forPodcast: true);

    final global = await database.playbackPreferences();
    final override = (await database.podcastPlaybackOverrides())[7];
    expect(global.speed, 1.4);
    expect(global.skipSilence, SkipSilenceStrength.enabled);
    expect(override?.speed, 2.05);
    expect(override?.skipSilence, SkipSilenceStrength.off);

    await controller.clearPodcastSpeedOverride();
    await controller.clearPodcastSkipSilenceOverride();
    expect(controller.speed, 1.4);
    expect(controller.skipSilence, SkipSilenceStrength.enabled);
    expect(await database.podcastPlaybackOverrides(), isEmpty);
  });

  test('sleep timer commands include fixed and end-of-episode modes', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.setSleepTimer(const Duration(minutes: 15));
    expect(handler.customActions, contains('setSleepTimer:900'));
    expect(controller.sleepTimerEndsAt, isNotNull);

    await controller.setSleepTimer(null, endOfEpisode: true);
    expect(handler.customActions, contains('setSleepTimer:end'));
    expect(controller.sleepAtEpisodeEnd, isTrue);
  });

  test('Podcasting 2.0 chapters hydrate without delaying playback', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'First');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    final chapterRequest = Completer<String>();
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
      chapterLoader: (_) => chapterRequest.future,
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });

    await controller.playEpisode(episode);
    expect(handler.playCalls, 1);
    expect(controller.chapters, isEmpty);

    chapterRequest.complete(
      '[{"startTime":0,"title":"Opening"},{"startTime":30,"title":"Topic"}]',
    );
    await pumpEventQueue();

    expect(controller.chapters.map((chapter) => chapter.title), [
      'Opening',
      'Topic',
    ]);
  });

  test('the ticker runs only while it has something to do', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'Ticking');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    final routine = <int>[];
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
      recordProgress: (_, position) async => routine.add(position.inSeconds),
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });
    await controller.ready;
    expect(controller.tickInterval, isNull);

    await controller.playEpisode(episode);
    handler.playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.ready,
        playing: true,
        updatePosition: const Duration(seconds: 20),
      ),
    );
    await pumpEventQueue();
    expect(controller.tickInterval, const Duration(seconds: 1));

    // In the background only the position saves need it.
    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(controller.tickInterval, PlayerController.persistInterval);
    handler.playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.ready,
        playing: true,
        updatePosition: const Duration(seconds: 35),
      ),
    );
    await pumpEventQueue();
    controller.tickForTest();
    await pumpEventQueue();
    expect(routine, [35]);

    handler.playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.ready,
        updatePosition: const Duration(seconds: 25),
      ),
    );
    await pumpEventQueue();
    expect(controller.tickInterval, isNull);

    // A sleep timer counts down on screen even while paused.
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await controller.setSleepTimer(const Duration(minutes: 5));
    expect(controller.tickInterval, const Duration(seconds: 1));
  });

  test('a downloaded episode is scanned for silences once', () async {
    final database = AppDatabase(NativeDatabase.memory());
    final handler = _RecordingAudioHandler();
    final episode = _episode(1, title: 'Downloaded');
    await database.into(database.podcastRows).insert(_podcast);
    await database.into(database.episodeRows).insert(episode);
    await database.setGlobalPlaybackPreferences(
      const PlaybackPreferences(skipSilence: SkipSilenceStrength.enabled),
    );
    await database.upsertDownloadJob(
      DownloadJobRowsCompanion.insert(
        episodeId: const Value(1),
        sourceUrl: episode.audioUrl,
        filePath: '/downloads/one.mp3',
        partialPath: '/downloads/one.mp3.part',
        state: 'completed',
        createdAt: DateTime.utc(2026, 8, 10),
        updatedAt: DateTime.utc(2026, 8, 10),
      ),
    );
    final scanner = _FakeLevelScanner(
      Uint8List.fromList([
        for (var i = 0; i < 20; i++) ...[...List.filled(30, 70), 60, 60],
        ...List.filled(150, 10),
        for (var i = 0; i < 20; i++) ...[...List.filled(30, 70), 60, 60],
      ]),
    );
    final controller = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
      levelScanner: scanner,
    );
    addTearDown(() {
      controller.dispose();
      return database.close();
    });
    controller.syncDownloadJobs(await database.downloadJobs());

    await controller.playEpisode(episode);
    await controller.silenceScansSettled;

    expect(scanner.paths, ['/downloads/one.mp3']);
    final stored = SilenceMap.decode(await database.silenceMapFor(1));
    expect(stored?.ranges, hasLength(1));
    expect(
      handler.customActions,
      contains('$setSilenceMapAction:1=${stored!.toFlatList()}'),
    );

    // Another session reads the saved map instead of scanning again.
    final later = PlayerController(
      database,
      handler,
      (_, _) async {},
      (_, _) async {},
      levelScanner: scanner,
    );
    addTearDown(later.dispose);
    later.syncDownloadJobs(await database.downloadJobs());
    await later.playEpisode(episode);
    await later.silenceScansSettled;
    expect(scanner.paths, hasLength(1));
  });
}

const _podcast = PodcastRecord(
  id: 7,
  title: 'Test Cast',
  author: 'Podpine',
  artworkUrl: 'https://example.test/artwork.png',
  description: '',
  feedUrl: 'https://example.test/feed.xml',
  episodeCount: 2,
  websiteUrl: '',
  categoriesJson: '[]',
  explicit: false,
  podcastIndexId: 0,
);

EpisodeRecord _episode(int id, {required String title}) => EpisodeRecord(
  id: id,
  podcastId: 7,
  podcastTitle: 'Test Cast',
  title: title,
  description: 'Episode description',
  artworkUrl: 'https://example.test/artwork.png',
  audioUrl: 'https://example.test/$id.mp3',
  publishedAt: DateTime.utc(2026, 8, 10),
  durationSeconds: 120,
  positionSeconds: 12,
  completed: false,
  queued: false,
  downloaded: false,
  isYoutube: false,
  chaptersJson: '[]',
  playbackIntent: 'progress',
  playbackMediaIdentity: 'https://example.test/$id.mp3',
  updatedAt: DateTime.utc(2026, 8, 10),
);

class _RecordingAudioHandler extends BaseAudioHandler {
  _RecordingAudioHandler({
    this.resetPositionWhileSelecting = false,
    this.dropSeeks = 0,
  });

  final bool resetPositionWhileSelecting;

  /// How many seeks to record but ignore, like a player that is not ready.
  int dropSeeks;
  List<MediaItem> receivedQueue = <MediaItem>[];
  final queueUpdates = <List<MediaItem>>[];
  final selectedIndices = <int>[];
  final seeks = <Duration>[];
  final speedCalls = <double>[];
  final customActions = <String>[];
  final commands = <String>[];
  int playCalls = 0;
  int pauseCalls = 0;
  int previousCalls = 0;
  int nextCalls = 0;
  int prepareCalls = 0;

  @override
  Future<void> updateQueue(List<MediaItem> items) async {
    receivedQueue = List<MediaItem>.of(items);
    queueUpdates.add(receivedQueue);
    queue.add(receivedQueue);
    if (resetPositionWhileSelecting) {
      playbackState.add(
        playbackState.value.copyWith(updatePosition: Duration.zero),
      );
      await pumpEventQueue();
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    selectedIndices.add(index);
    mediaItem.add(receivedQueue[index]);
    playbackState.add(
      resetPositionWhileSelecting
          ? playbackState.value.copyWith(
              queueIndex: index,
              updatePosition: Duration.zero,
            )
          : playbackState.value.copyWith(queueIndex: index),
    );
    if (resetPositionWhileSelecting) await pumpEventQueue();
  }

  @override
  Future<void> play() async {
    playCalls++;
    commands.add('play');
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.ready,
        playing: true,
      ),
    );
  }

  @override
  Future<void> prepare() async {
    prepareCalls++;
    commands.add('prepare');
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    playbackState.add(playbackState.value.copyWith(playing: false));
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    if (dropSeeks > 0) {
      dropSeeks--;
      return;
    }
    playbackState.add(playbackState.value.copyWith(updatePosition: position));
  }

  @override
  Future<void> setSpeed(double speed) async {
    speedCalls.add(speed);
    commands.add('speed:$speed');
    playbackState.add(playbackState.value.copyWith(speed: speed));
  }

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    final Object? value;
    if (name == setSkipSilenceAction) {
      value = extras?['strength'];
    } else if (name == setSilenceMapAction) {
      value = '${extras?['episodeId']}=${extras?['ranges']}';
    } else if (extras?['endOfEpisode'] == true) {
      value = 'end';
    } else {
      value = extras?['seconds'];
    }
    customActions.add('$name:$value');
    commands.add('$name:$value');
    if (name == setSkipSilenceAction) {
      return <String, dynamic>{
        'strength': value,
        'mode': value == 'off' ? 'off' : 'native',
      };
    }
    return null;
  }

  @override
  Future<void> skipToPrevious() async {
    previousCalls++;
  }

  @override
  Future<void> skipToNext() async {
    nextCalls++;
  }
}

class _FakeLevelScanner implements AudioLevelScanner {
  _FakeLevelScanner(this.levels);

  final Uint8List levels;
  final paths = <String>[];

  @override
  Future<Uint8List?> scanLevels(String path) async {
    paths.add(path);
    return levels;
  }
}
