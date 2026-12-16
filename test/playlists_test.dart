import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:podpine/app_controller.dart';
import 'package:podpine/core/backend/pinepods_backend.dart';
import 'package:podpine/core/database/app_database.dart';
import 'package:podpine/core/storage/credential_store.dart';
import 'package:podpine/core/theme.dart';
import 'package:podpine/features/player/player_controller.dart';
import 'package:podpine/features/playlists/playlists_screen.dart';
import 'package:podpine/l10n/generated/app_localizations.dart';
import 'package:podpine/providers.dart';

void main() {
  late AppDatabase database;

  setUp(() => database = AppDatabase(NativeDatabase.memory()));

  AppController controller() => AppController(
    database,
    const CredentialStore(FlutterSecureStorage()),
    connectivityChanges: const Stream.empty(),
  )..initialized = true;

  group('connected to Pinepods', () {
    tearDown(() => database.close());

    test('lists playlists and caches episodes from known podcasts', () async {
      await database.into(database.podcastRows).insert(_podcast);
      final app = controller()
        ..userId = 42
        ..backend = PinepodsBackend(
          serverUrl: 'https://pods.example.test',
          apiKey: 'key',
          client: MockClient((request) async {
            final body = switch (request.url.path) {
              '/api/data/get_playlists' => {
                'playlists': [
                  {
                    'playlist_id': 3,
                    'name': 'Quick Listens',
                    'episode_count': 2,
                  },
                ],
              },
              '/api/data/get_playlist_episodes' => {
                'episodes': [
                  _row(501, podcastId: -7, title: 'Known show'),
                  _row(502, podcastId: 99, title: 'Unknown show'),
                ],
                'total': 2,
              },
              _ => throw StateError('Unexpected ${request.url}'),
            };
            return http.Response(jsonEncode(body), 200);
          }),
        );

      expect(app.supportsPlaylists, isTrue);
      final playlists = await app.playlists();
      expect(playlists.single.name, 'Quick Listens');

      final ids = await app.playlistEpisodeIds(playlists.single);
      expect(ids, [501]);
      final cached = await database.episodeById(501);
      expect(cached?.title, 'Known show');
      expect(cached?.podcastId, -7);
      expect(await database.episodeById(502), isNull);
    });

    test('a server without playlists shows none', () async {
      final app = controller();
      expect(app.supportsPlaylists, isFalse);
      expect(await app.playlists(), isEmpty);
    });
  });

  group('screens', () {
    late _RecordingPlayer player;

    Future<void> pump(WidgetTester tester) async {
      final app = controller()..demoMode = true;
      player = _RecordingPlayer(database);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            appControllerProvider.overrideWith((ref) => app),
            playerControllerProvider.overrideWith((ref) => player),
          ],
          child: MaterialApp(
            theme: PodpineTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: PlaylistsScreen()),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
    }

    testWidgets('opens a playlist, plays it and queues it', (tester) async {
      await tester.runAsync(() async {
        await database.into(database.podcastRows).insert(_podcast);
        await database
            .into(database.episodeRows)
            .insert(_episode(-1, 'Older', DateTime.utc(2026, 12, 1)));
        await database
            .into(database.episodeRows)
            .insert(_episode(-2, 'Newer', DateTime.utc(2026, 12, 9)));
      });
      await pump(tester);
      await settle(tester);

      expect(find.text('3 PLAYLISTS'), findsOneWidget);
      expect(find.text('Fresh releases'), findsOneWidget);
      expect(find.text('2 EPISODES — BUILT IN'), findsWidgets);

      await tester.tap(find.text('Fresh releases'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await settle(tester);

      expect(find.text('EPISODES — 02'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Newer')).dy,
        lessThan(tester.getTopLeft(find.text('Older')).dy),
      );

      await tester.tap(find.text('PLAY'));
      await tester.pump();
      expect(player.played.single.title, 'Newer');

      await tester.tap(find.text('QUEUE ALL'));
      await settle(tester);
      expect(find.text('Added 2 episodes to the queue'), findsOneWidget);
      final queued = await tester.runAsync(() => database.allEpisodes());
      expect(queued!.every((episode) => episode.queued), isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await database.close();
    });
  });
}

Map<String, Object?> _row(
  int id, {
  required int podcastId,
  required String title,
}) => {
  'episodeid': id,
  'podcastid': podcastId,
  'podcastname': 'Server name',
  'episodetitle': title,
  'episodeurl': 'https://example.test/$id.mp3',
  'episodepubdate': '2026-12-01T00:00:00',
  'episodeduration': 600,
  'listenduration': 0,
  'completed': false,
};

class _RecordingPlayer extends PlayerController {
  _RecordingPlayer(AppDatabase database)
    : super(database, BaseAudioHandler(), (_, _) async {}, (_, _) async {});

  final played = <EpisodeRecord>[];

  @override
  Future<void> playEpisode(EpisodeRecord episode) async => played.add(episode);
}

const _podcast = PodcastRecord(
  id: -7,
  title: 'Test Cast',
  author: '',
  artworkUrl: '',
  description: '',
  feedUrl: '',
  episodeCount: 2,
  websiteUrl: '',
  categoriesJson: '[]',
  explicit: false,
  podcastIndexId: 0,
);

EpisodeRecord _episode(int id, String title, DateTime published) =>
    EpisodeRecord(
      id: id,
      podcastId: -7,
      podcastTitle: 'Test Cast',
      title: title,
      description: '',
      artworkUrl: '',
      audioUrl: 'https://example.test/$id.mp3',
      publishedAt: published,
      durationSeconds: 1800,
      positionSeconds: 0,
      completed: false,
      queued: false,
      downloaded: false,
      isYoutube: false,
      chaptersJson: '[]',
      playbackIntent: 'progress',
      playbackMediaIdentity: 'https://example.test/$id.mp3',
      updatedAt: published,
    );
