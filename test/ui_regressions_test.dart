import 'package:audio_service/audio_service.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/app_controller.dart';
import 'package:podpine/core/backend/podcast_backend.dart';
import 'package:podpine/core/database/app_database.dart';
import 'package:podpine/core/storage/credential_store.dart';
import 'package:podpine/features/player/player_bar.dart';
import 'package:podpine/features/player/player_controller.dart';
import 'package:podpine/providers.dart';

void main() {
  group('podcasts without a feed URL', () {
    late AppDatabase database;
    late AppController app;

    setUp(() async {
      database = AppDatabase(NativeDatabase.memory());
      app = AppController(
        database,
        const CredentialStore(FlutterSecureStorage()),
        connectivityChanges: const Stream.empty(),
      );
      // Two subscriptions that both sync without a feed URL, as the demo
      // library and some Pinepods payloads do.
      await database.batch(
        (batch) => batch.insertAll(database.podcastRows, const [
          PodcastRowsCompanion(id: Value(1), title: Value('First')),
          PodcastRowsCompanion(id: Value(2), title: Value('Second')),
        ]),
      );
    });
    tearDown(() => database.close());

    test('never match by an empty feed URL', () async {
      expect(await database.podcastByFeedUrl(''), isNull);
      expect(await app.isSubscribed(''), isFalse);
    });

    test('open their cached details by local id', () async {
      final details = await app.cachedPodcastDetails(_remote(id: 2));

      expect(details.subscribed, isTrue);
      expect(details.podcast.title, 'Second');
    });

    test('duplicate feed URLs resolve instead of throwing', () async {
      await (database.update(
        database.podcastRows,
      )).write(const PodcastRowsCompanion(feedUrl: Value('https://f.test')));

      expect(await database.podcastByFeedUrl('https://f.test'), isNotNull);
    });
  });

  testWidgets('skip buttons show the interval they actually skip', (
    tester,
  ) async {
    final database = AppDatabase(NativeDatabase.memory());
    final skips = <int>[];
    final player = _RecordingPlayer(database, skips)..current = _episode;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [playerControllerProvider.overrideWith((ref) => player)],
        child: const MaterialApp(
          home: Scaffold(bottomNavigationBar: PlayerBar()),
        ),
      ),
    );

    final back = find.widgetWithIcon(IconButton, Icons.replay_rounded).first;
    expect(
      find.descendant(of: back, matching: find.text('$skipBackSeconds')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.replay_10_rounded), findsNothing);
    await tester.tap(back);
    await tester.tap(find.text('$skipForwardSeconds'));
    expect(skips, [-skipBackSeconds, skipForwardSeconds]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await database.close();
    await tester.pump();
  });
}

class _RecordingPlayer extends PlayerController {
  _RecordingPlayer(AppDatabase database, this.skips)
    : super(database, BaseAudioHandler(), (_, _) async {}, (_, _) async {});

  final List<int> skips;

  @override
  Future<void> skip(int seconds) async => skips.add(seconds);
}

RemotePodcast _remote({required int id}) => RemotePodcast(
  id: id,
  title: 'Seed',
  author: '',
  artworkUrl: '',
  description: '',
  feedUrl: '',
  episodeCount: 0,
);

final _episode = EpisodeRecord(
  id: 1,
  podcastId: 1,
  podcastTitle: 'Cast',
  title: 'Episode',
  description: '',
  artworkUrl: '',
  audioUrl: 'https://example.com/1.mp3',
  publishedAt: DateTime.utc(2026, 8, 16),
  durationSeconds: 180,
  positionSeconds: 0,
  completed: false,
  queued: false,
  downloaded: false,
  isYoutube: false,
  chaptersJson: '[]',
  playbackIntent: 'progress',
  playbackMediaIdentity: 'https://example.com/1.mp3',
  updatedAt: DateTime.utc(2026, 8, 16),
);
