# Testing

## Running

```sh
flutter test                       # unit + widget tests (what CI runs)
flutter test test/queue_sync_test.dart
flutter test --coverage            # writes coverage/lcov.info (git-ignored)
flutter test integration_test      # needs a device or emulator
```

CI (`.github/workflows/mobile-ci.yml`) also checks formatting, runs
`flutter analyze --fatal-infos`, and fails if the generated Drift files are
stale.

## What exists

All suites live in `test/`; fixtures for Pinepods API responses are in
`test/fixtures/pinepods/`.

| Area | Files | Tests |
| --- | --- | --- |
| Pinepods API parsing and errors | `pinepods_backend_test` | 16 |
| Player and playback | `player_controller_test`, `playback_options_test`, `playback_sync_test` | 21 |
| Sync and queue | `sync_engine_test`, `queue_sync_test`, `queue_order_test`, `app_controller_queue_test`, `background_sync_test` | 19 |
| Downloads | `download_manager_test`, `download_rules_test`, `download_storage_screen_test`, `integration_test/download_platform_test` | 21 |
| Screens | `home_filter_test`, `inbox_test`, `inbox_remove_test`, `library_screen_test`, `queue_screen_test`, `multi_select_test`, `discovery_flow_test`, `widget_test` | 18 |
| Accessibility and layout | `accessibility_responsive_test` (breakpoints, 200% text, semantics, contrast, goldens) | 8 |
| UI regressions | `ui_regressions_test` (feed-URL crash, skip icons) | 4 |
| Other | `database_migration_test`, `metadata_sanitizer_test`, `artwork_test`, `diagnostics_test` | 10 |

## Goldens vs. review screenshots

- `test/goldens/*.png` are **regression goldens** for the empty shell at three
  breakpoints. Text renders as boxes (the test font), and a 2.5% tolerance
  absorbs Linux/macOS rasterization differences. Regenerate with
  `flutter test test/accessibility_responsive_test.dart --update-goldens`.
- `test/ui_review/` is a **review harness**, not a gate: it renders every
  screen with real fonts and the demo library into `docs/ui/screenshots/`.
  It's skipped unless `--dart-define=SCREENSHOTS=true` is set. See
  [ui/README.md](ui/README.md).

## Writing widget tests

The patterns that work with Drift and the player:

- Use `AppDatabase(NativeDatabase.memory())`, and close it **after**
  unmounting the tree (`pumpWidget(SizedBox.shrink())`, `pump`, then close),
  otherwise Drift's stream timers trip "Timer still pending".
- Seed the database inside `tester.runAsync(...)` when the widget reads real
  Drift streams, or override the stream providers with `Stream.value(...)`.
- Pass `connectivityChanges: const Stream.empty()` to `AppController` so
  tests don't touch the platform connectivity plugin.
- Create `PlayerController` inside the provider override, not eagerly: it
  starts a periodic timer that only provider disposal cancels.

## Gaps worth filling next

- No widget test for `SearchScreen` (discovery is tested only at the
  controller level). `ConnectScreen`, `EpisodeDetailScreen` and the full
  player have smoke tests only: no validation, error or action coverage.
- No test for disconnect / leave-demo clearing local data.
- Goldens cover only the empty shell; once the UI rebuild settles, promote
  key review screenshots to real goldens (with bundled fonts they become
  deterministic).
