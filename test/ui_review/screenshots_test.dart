// Renders every primary screen with real fonts and the demo library so the
// UI can be reviewed without a device. This is a review tool, not a
// regression gate: it is skipped unless SCREENSHOTS is defined.
//
//   flutter test test/ui_review --update-goldens --dart-define=SCREENSHOTS=true
//   flutter test test/ui_review --update-goldens \
//     --dart-define=SCREENSHOTS=true --dart-define=SCREENSHOT_LOOK=ios
//
// Output lands in docs/ui/screenshots/<look>/. See docs/ui/README.md.
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/app.dart';
import 'package:podpine/app_controller.dart';
import 'package:podpine/core/database/app_database.dart';
import 'package:podpine/core/downloads/download_manager.dart';
import 'package:podpine/core/storage/credential_store.dart';
import 'package:podpine/features/player/player_controller.dart';
import 'package:podpine/core/theme.dart';
import 'package:podpine/features/shell/app_shell.dart';
import 'package:podpine/features/queue/up_next_screen.dart';
import 'package:podpine/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _enabled = bool.fromEnvironment('SCREENSHOTS');
const _look = String.fromEnvironment(
  'SCREENSHOT_LOOK',
  defaultValue: 'android',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (_enabled) await _loadFonts();
  });

  const phone = Size(390, 844);
  const tablet = Size(1280, 800);

  for (final brightness in Brightness.values) {
    final mode = brightness.name;
    testWidgets('connect ($mode)', skip: !_enabled, (tester) async {
      final session = await _Session.pump(
        tester,
        phone,
        brightness,
        connected: false,
      );
      await _shot('connect_$mode');
      await session.dispose(tester);
    });

    final sections = ['Up next', 'Inbox', 'Library', 'Playlists'];
    for (final section in sections) {
      testWidgets('$section ($mode)', skip: !_enabled, (tester) async {
        final session = await _Session.pump(tester, phone, brightness);
        await session.selectTab(tester, section);
        await _shot('${section.toLowerCase().replaceAll(' ', '_')}_$mode');
        await session.dispose(tester);
      });
    }

    testWidgets('find ($mode)', skip: !_enabled, (tester) async {
      final session = await _Session.pump(tester, phone, brightness);
      await tester.tap(find.text('FIND'));
      await _settle(tester);
      await _shot('find_$mode');
      await session.dispose(tester);
    });

    testWidgets('settings ($mode)', skip: !_enabled, (tester) async {
      final session = await _Session.pump(tester, phone, brightness);
      await tester.tap(find.byTooltip('Settings'));
      await _settle(tester);
      await _shot('settings_$mode');
      await session.dispose(tester);
    });

    testWidgets('all episodes ($mode)', skip: !_enabled, (tester) async {
      final session = await _Session.pump(tester, phone, brightness);
      await session.openAllEpisodes(tester);
      await _shot('all_episodes_$mode');
      await session.dispose(tester);
    });

    testWidgets('mini player ($mode)', skip: !_enabled, (tester) async {
      final session = await _Session.pump(
        tester,
        phone,
        brightness,
        withNowPlaying: true,
      );
      await _shot('up_next_now_playing_$mode');
      await tester.tap(find.text(session.nowPlaying!.title).last);
      await _settle(tester);
      await _shot('player_full_$mode');
      await tester.tap(find.text('Chapters').first);
      await _settle(tester);
      await _shot('player_chapters_$mode');
      await session.dispose(tester);
    });

    testWidgets('podcast detail ($mode)', skip: !_enabled, (tester) async {
      final session = await _Session.pump(tester, phone, brightness);
      await session.selectTab(tester, 'Library');
      await tester.tap(find.text('Field Notes').first);
      await _settle(tester);
      await _shot('podcast_detail_$mode');
      await session.dispose(tester);
    });

    testWidgets('episode detail ($mode)', skip: !_enabled, (tester) async {
      final session = await _Session.pump(tester, phone, brightness);
      await session.openAllEpisodes(tester);
      await tester.tap(find.text('Designing for the moments between').first);
      await _settle(tester);
      await _shot('episode_detail_$mode');
      await session.dispose(tester);
    });

    testWidgets('tablet home ($mode)', skip: !_enabled, (tester) async {
      final session = await _Session.pump(
        tester,
        tablet,
        brightness,
        withNowPlaying: true,
      );
      await _shot('tablet_up_next_$mode');
      await session.dispose(tester);
    });
  }

  testWidgets('up next at 200% text', skip: !_enabled, (tester) async {
    final session = await _Session.pump(
      tester,
      phone,
      Brightness.light,
      textScale: 2,
    );
    await _shot('up_next_text200_light');
    await session.dispose(tester);
  });
}

Future<void> _shot(String name) => expectLater(
  find.byType(MaterialApp),
  matchesGoldenFile('../../docs/ui/screenshots/$_look/$name.png'),
);

/// Drift streams and image loading need real async turns between frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

class _Session {
  _Session(this.database, this.nowPlaying);

  final AppDatabase database;
  final EpisodeRecord? nowPlaying;

  static Future<_Session> pump(
    WidgetTester tester,
    Size size,
    Brightness brightness, {
    bool connected = true,
    bool withNowPlaying = false,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearAllTestValues();
    });
    SharedPreferences.setMockInitialValues({});

    final database = AppDatabase(NativeDatabase.memory());
    final app = AppController(
      database,
      const CredentialStore(FlutterSecureStorage()),
      connectivityChanges: const Stream.empty(),
      playbackDeviceId: 'screenshot-device',
    )..initialized = true;
    EpisodeRecord? nowPlaying;
    if (connected) {
      await tester.runAsync(app.enterDemo);
      if (withNowPlaying) {
        final episodes = await tester.runAsync(
          () => database.watchAllEpisodes().first,
        );
        nowPlaying = episodes!.firstWhere((e) => e.positionSeconds > 0);
      }
    }
    final handler = _SilentAudioHandler();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          audioHandlerProvider.overrideWithValue(handler),
          appControllerProvider.overrideWith((ref) => app),
          // Created lazily so screens that never read it leave no timers.
          playerControllerProvider.overrideWith(
            (ref) => PlayerController(
              database,
              handler,
              (_, _) async {},
              (_, _) async {},
            )..current = nowPlaying,
          ),
          downloadManagerProvider.overrideWith(
            (ref) => DownloadManager(database),
          ),
        ],
        child: const PodpineApp(),
      ),
    );
    await _settle(tester);
    return _Session(database, nowPlaying);
  }

  Future<void> selectTab(WidgetTester tester, String label) async {
    final destination = find.descendant(
      of: find.byType(SectionTabs),
      matching: find.text(label),
    );
    await tester.ensureVisible(destination);
    await tester.pump();
    await tester.tap(destination);
    await _settle(tester);
  }

  Future<void> openAllEpisodes(WidgetTester tester) async {
    final link = find.text('ALL EPISODES →');
    await tester.scrollUntilVisible(
      link,
      200,
      scrollable: find
          .descendant(
            of: find.byType(UpNextScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(link);
    await _settle(tester);
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await tester.runAsync(database.close);
    await tester.pump();
  }
}

class _SilentAudioHandler extends BaseAudioHandler {}

/// Registers real glyphs for every family the theme names. Android has no
/// Georgia, so the default look substitutes Roboto, which is what Android
/// users actually see. The `ios` look loads the macOS copy of Georgia.
Future<void> _loadFonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot == null) {
    throw StateError('FLUTTER_ROOT is not set; run via `flutter test`.');
  }
  final fonts = '$flutterRoot/bin/cache/artifacts/material_fonts';
  final roboto = [
    for (final weight in ['Regular', 'Medium', 'Bold', 'Italic'])
      '$fonts/Roboto-$weight.ttf',
  ];
  const georgiaDir = '/System/Library/Fonts/Supplemental';
  final georgia = _look == 'ios'
      ? [
          '$georgiaDir/Georgia.ttf',
          '$georgiaDir/Georgia Bold.ttf',
          '$georgiaDir/Georgia Italic.ttf',
        ]
      : roboto;

  final families = <String, List<String>>{
    'Roboto': roboto,
    'sans-serif': roboto,
    'Georgia': georgia,
    'MaterialIcons': ['$fonts/MaterialIcons-Regular.otf'],
    PodpineTheme.displayFamily: [
      for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold'])
        'assets/fonts/BricolageGrotesque-$weight.ttf',
    ],
    PodpineTheme.monoFamily: [
      for (final weight in ['Regular', 'Medium', 'SemiBold'])
        'assets/fonts/IBMPlexMono-$weight.ttf',
    ],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final path in entry.value) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}
