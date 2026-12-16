import 'package:audio_service/audio_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/app_controller.dart';
import 'package:podpine/core/app_preferences.dart';
import 'package:podpine/core/database/app_database.dart';
import 'package:podpine/core/downloads/download_manager.dart';
import 'package:podpine/core/storage/credential_store.dart';
import 'package:podpine/core/theme.dart';
import 'package:podpine/features/player/player_bar.dart';
import 'package:podpine/features/player/player_controller.dart';
import 'package:podpine/features/shared/linkified_text.dart';
import 'package:podpine/features/search/search_screen.dart';
import 'package:podpine/features/playlists/playlists_screen.dart';
import 'package:podpine/features/shell/app_shell.dart';
import 'package:podpine/l10n/generated/app_localizations.dart';
import 'package:podpine/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/link.dart';

void main() {
  testWidgets('what is playing stays in view on pages opened over sections', (
    tester,
  ) async {
    final cleanup = await _pumpShell(
      tester,
      const Size(390, 844),
      nowPlaying: _playing,
    );
    expect(_inBar('Long conversation'), findsOneWidget);

    await tester.tap(find.text('FIND'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(_inBar('Long conversation'), findsOneWidget);

    // Switching sections closes the page.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsNothing);
    expect(
      tester.widget<SectionTabs>(find.byType(SectionTabs)).selectedIndex,
      2,
    );
    expect(_inBar('Long conversation'), findsOneWidget);
    await cleanup();
  });

  testWidgets('dragging the seek bar seeks once, on release, in h:mm:ss', (
    tester,
  ) async {
    final seeks = <Duration>[];
    final cleanup = await _pumpShell(
      tester,
      const Size(390, 844),
      nowPlaying: _playing,
      seeks: seeks,
    );
    await tester.tap(_inBar('Long conversation'));
    await tester.pumpAndSettle();
    expect(find.text('-2:00:00'), findsOneWidget);

    final slider = find.byType(Slider);
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(seeks, isEmpty);
    expect(find.textContaining(RegExp(r'^1:\d\d:\d\d$')), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(seeks, hasLength(1));
    expect(seeks.single, greaterThan(const Duration(hours: 1)));
    await cleanup();
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  late GoldenFileComparator originalGoldenComparator;
  setUpAll(() {
    originalGoldenComparator = goldenFileComparator;
    final localComparator = originalGoldenComparator;
    if (localComparator is LocalFileComparator) {
      goldenFileComparator = _TolerantGoldenFileComparator(
        localComparator.basedir.resolve('accessibility_responsive_test.dart'),
        // Linux rasterizes the compact phone shell about 2.2% differently
        // from the macOS-generated baseline. Breakpoint structure and
        // overflow behavior are asserted separately below.
        precisionTolerance: .025,
      );
    }
  });
  tearDownAll(() => goldenFileComparator = originalGoldenComparator);

  testWidgets('phone breakpoint has screenshot coverage', (tester) async {
    final cleanup = await _pumpShell(tester, const Size(360, 800));

    expect(find.byType(SectionTabs), findsOneWidget);
    expect(find.byType(BottomBar), findsOneWidget);
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/app_shell_phone.png'),
    );
    await cleanup();
  });

  testWidgets('tablet breakpoint has screenshot coverage', (tester) async {
    final cleanup = await _pumpShell(tester, const Size(900, 1100));

    expect(find.byType(SectionTabs), findsOneWidget);
    expect(
      tester.getSize(find.byType(IndexedStack).first).width,
      AppShell.maxContentWidth,
    );
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/app_shell_tablet.png'),
    );
    await cleanup();
  });

  testWidgets('web breakpoint has screenshot coverage', (tester) async {
    final cleanup = await _pumpShell(tester, const Size(1440, 900));

    expect(
      tester.getSize(find.byType(IndexedStack).first).width,
      AppShell.maxContentWidth,
    );
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/app_shell_web.png'),
    );
    await cleanup();
  });

  testWidgets('large accessibility text does not overflow key shell screens', (
    tester,
  ) async {
    final cleanup = await _pumpShell(
      tester,
      const Size(360, 800),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();

    expect(
      tester.widget<SectionTabs>(find.byType(SectionTabs)).selectedIndex,
      1,
    );
    expect(tester.takeException(), isNull);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();

    expect(
      tester.widget<SectionTabs>(find.byType(SectionTabs)).selectedIndex,
      3,
    );
    expect(find.byType(PlaylistsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();

    expect(find.byType(SearchScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await cleanup();
  });

  testWidgets('show-note URLs expose keyboard-focusable links', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _localizedApp(
        home: const Scaffold(
          body: LinkifiedText(
            'Read https://example.com/episode for the full transcript.',
          ),
        ),
      ),
    );

    expect(find.byType(Link), findsOneWidget);
    expect(
      find.bySemanticsLabel('Open https://example.com/episode'),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, isNotNull);
    semantics.dispose();
  });

  testWidgets('playback controls have labels and reduced motion', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final database = AppDatabase(NativeDatabase.memory());
    final player = PlayerController(
      database,
      _TestAudioHandler(),
      (_, _) async {},
      (_, _) async {},
    )..current = _episode;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [playerControllerProvider.overrideWith((ref) => player)],
        child: _localizedApp(
          disableAnimations: true,
          home: const Scaffold(bottomNavigationBar: PlayerBar()),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Skip back 15 seconds'), findsOneWidget);
    expect(find.bySemanticsLabel('Play'), findsOneWidget);
    expect(find.bySemanticsLabel('Skip forward 30 seconds'), findsOneWidget);

    await tester.tap(find.text('Accessible episode'));
    await tester.pump();
    expect(find.text('SHOW NOTES'), findsOneWidget);

    semantics.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await database.close();
    await tester.pump();
  });

  test('light and dark content colors meet WCAG AA text contrast', () {
    for (final theme in [PodpineTheme.light, PodpineTheme.dark]) {
      final scheme = theme.colorScheme;
      expect(
        _contrast(scheme.onSurface, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.onPrimary, scheme.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.onErrorContainer, scheme.errorContainer),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  test('theme selection persists', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = AppPreferences();
    await preferences.setThemeMode(ThemeMode.dark);
    final restored = AppPreferences();
    await pumpEventQueue();

    expect(restored.themeMode, ThemeMode.dark);
  });
}

Finder _inBar(String text) =>
    find.descendant(of: find.byType(PlayerBar), matching: find.text(text));

final _playing = EpisodeRecord(
  id: 501,
  podcastId: 7,
  podcastTitle: 'Test Cast',
  title: 'Long conversation',
  description: '',
  artworkUrl: '',
  audioUrl: 'https://example.test/501.mp3',
  publishedAt: DateTime.utc(2026, 12, 1),
  durationSeconds: 2 * 3600,
  positionSeconds: 0,
  completed: false,
  queued: false,
  downloaded: false,
  isYoutube: false,
  chaptersJson: '[]',
  playbackIntent: 'progress',
  playbackMediaIdentity: 'https://example.test/501.mp3',
  updatedAt: DateTime.utc(2026, 12, 1),
);

Future<Future<void> Function()> _pumpShell(
  WidgetTester tester,
  Size size, {
  double textScale = 1,
  EpisodeRecord? nowPlaying,
  List<Duration>? seeks,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final database = AppDatabase(NativeDatabase.memory());
  final app =
      AppController(database, const CredentialStore(FlutterSecureStorage()))
        ..initialized = true
        ..connected = true
        ..demoMode = true;
  final player = PlayerController(
    database,
    _TestAudioHandler(seeks),
    (_, _) async {},
    (_, _) async {},
  )..current = nowPlaying;
  final downloads = DownloadManager(database);
  Future<void> cleanup() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await database.close();
    await tester.pump();
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        appControllerProvider.overrideWith((ref) => app),
        playerControllerProvider.overrideWith((ref) => player),
        downloadManagerProvider.overrideWith((ref) => downloads),
        podcastsProvider.overrideWith(
          (ref) => Stream.value(const <PodcastRecord>[]),
        ),
        episodesProvider.overrideWith(
          (ref) => Stream.value(const <EpisodeRecord>[]),
        ),
        queueProvider.overrideWith(
          (ref) => Stream.value(const <EpisodeRecord>[]),
        ),
        inboxUnreadCountProvider.overrideWith((ref) => Stream.value(0)),
        downloadJobsProvider.overrideWith(
          (ref) => Stream.value(const <DownloadJobRecord>[]),
        ),
      ],
      child: _localizedApp(textScale: textScale, home: const AppShell()),
    ),
  );
  await tester.pumpAndSettle();
  return cleanup;
}

Widget _localizedApp({
  required Widget home,
  double textScale = 1,
  bool disableAnimations = false,
}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: PodpineTheme.light,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: disableAnimations,
    ),
    child: child!,
  ),
  home: home,
);

double _contrast(Color first, Color second) {
  final brightest = first.computeLuminance() > second.computeLuminance()
      ? first
      : second;
  final darkest = identical(brightest, first) ? second : first;
  return (brightest.computeLuminance() + .05) /
      (darkest.computeLuminance() + .05);
}

class _TestAudioHandler extends BaseAudioHandler {
  _TestAudioHandler([this.seeks]);

  final List<Duration>? seeks;

  @override
  Future<void> seek(Duration position) async => seeks?.add(position);
}

class _TolerantGoldenFileComparator extends LocalFileComparator {
  _TolerantGoldenFileComparator(
    super.testFile, {
    required this.precisionTolerance,
  }) : assert(
         0 <= precisionTolerance && precisionTolerance <= 1,
         'precisionTolerance must be between 0 and 1',
       );

  final double precisionTolerance;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= precisionTolerance) {
      result.dispose();
      return true;
    }

    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

final _episode = EpisodeRecord(
  id: 21,
  podcastId: 7,
  podcastTitle: 'Accessible Cast',
  title: 'Accessible episode',
  description: 'Read https://example.com/notes for more.',
  artworkUrl: '',
  audioUrl: 'https://example.com/episode.mp3',
  publishedAt: DateTime.utc(2026, 8, 16),
  durationSeconds: 180,
  positionSeconds: 0,
  completed: false,
  queued: false,
  downloaded: false,
  isYoutube: false,
  chaptersJson: '[]',
  playbackIntent: 'progress',
  playbackMediaIdentity: 'https://example.com/episode.mp3',
  updatedAt: DateTime.utc(2026, 8, 16),
);
