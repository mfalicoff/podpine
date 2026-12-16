import 'package:audio_service/audio_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/app_controller.dart';
import 'package:podpine/core/database/app_database.dart';
import 'package:podpine/core/storage/credential_store.dart';
import 'package:podpine/core/theme.dart';
import 'package:podpine/features/home/home_screen.dart';
import 'package:podpine/features/player/player_controller.dart';
import 'package:podpine/features/queue/up_next_screen.dart';
import 'package:podpine/l10n/generated/app_localizations.dart';
import 'package:podpine/providers.dart';

void main() {
  late AppDatabase database;
  late _RecordingPlayer player;

  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    final app = AppController(
      database,
      const CredentialStore(FlutterSecureStorage()),
      connectivityChanges: const Stream.empty(),
    )..initialized = true;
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const Scaffold(body: UpNextScreen()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> tearDownTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await database.close();
  }

  setUp(() => database = AppDatabase(NativeDatabase.memory()));

  testWidgets('an unfinished episode leads with continue listening', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await database.into(database.podcastRows).insert(_podcast);
      await database
          .into(database.episodeRows)
          .insert(_episode(-1, 'Halfway there', positionSeconds: 600));
      await database
          .into(database.episodeRows)
          .insert(_episode(-2, 'Queued one'));
      await database.addToQueue(-2);
    });
    await pump(tester);

    expect(find.text('CONTINUE LISTENING'), findsOneWidget);
    expect(find.text('Halfway there'), findsOneWidget);
    expect(find.text('QUEUE — 01'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Play').first);
    expect(player.played.single.id, -1);
    await tearDownTree(tester);
  });

  testWidgets('the current episode is labelled now playing', (tester) async {
    await tester.runAsync(() async {
      await database.into(database.podcastRows).insert(_podcast);
      await database.into(database.episodeRows).insert(_episode(-3, 'On air'));
    });
    await pump(tester);
    player
      ..current = _episode(-3, 'On air')
      ..notifyListeners();
    await tester.pump();

    expect(find.text('NOW PLAYING'), findsOneWidget);
    expect(find.text('On air'), findsOneWidget);
    await tearDownTree(tester);
  });

  testWidgets('all episodes stays one tap away', (tester) async {
    await pump(tester);

    await tester.tap(find.text('ALL EPISODES →'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    await tearDownTree(tester);
  });

  testWidgets('covers step aside at large text sizes', (tester) async {
    await tester.runAsync(() async {
      await database.into(database.podcastRows).insert(_podcast);
      await database
          .into(database.episodeRows)
          .insert(_episode(-4, 'Long listen', positionSeconds: 60));
    });
    await pump(tester, textScale: 2);

    expect(find.text('Long listen'), findsOneWidget);
    expect(find.text('Test Cast'), findsNothing);
    expect(tester.takeException(), isNull);
    await tearDownTree(tester);
  });
}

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

EpisodeRecord _episode(int id, String title, {int positionSeconds = 0}) =>
    EpisodeRecord(
      id: id,
      podcastId: -7,
      podcastTitle: 'Test Cast',
      title: title,
      description: '',
      artworkUrl: '',
      audioUrl: 'https://example.test/$id.mp3',
      publishedAt: DateTime.utc(2026, 8, 10),
      durationSeconds: 1800,
      positionSeconds: positionSeconds,
      completed: false,
      queued: false,
      downloaded: false,
      isYoutube: false,
      chaptersJson: '[]',
      playbackIntent: 'progress',
      playbackMediaIdentity: 'https://example.test/$id.mp3',
      updatedAt: DateTime.utc(2026, 8, 10),
    );
