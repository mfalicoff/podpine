# Codebase tour

A map for getting back into Podpine. Read [ARCHITECTURE.md](ARCHITECTURE.md)
for the data-flow rules; this page explains where things live.

## Startup

`lib/main.dart` initializes Sentry, registers background sync
(`workmanager`), starts the `audio_service` handler, and runs `PodpineApp`
inside a Riverpod `ProviderScope`.

`lib/app.dart` picks the first screen from `AppController` state:

```
not initialized  -> boot screen (logo + spinner)
not connected    -> ConnectScreen (server URL + API key, or demo)
connected        -> AppShell (tabs + mini player)
```

Navigation is plain `Navigator.push` with `MaterialPageRoute`. `go_router` is
listed in `pubspec.yaml` but is **not used anywhere**: remove it or adopt it
during the UI rebuild.

## State and data

| Piece | File | Role |
| --- | --- | --- |
| Providers | `lib/providers.dart` | Every Riverpod provider. Screens watch Drift streams through these. |
| `AppController` | `lib/app_controller.dart` | Session, connect/demo/disconnect, refresh, and optimistic mutations (played, queue, subscribe). Large (900 lines): candidate for splitting. |
| `AppDatabase` | `lib/core/database/app_database.dart` | Drift schema (v11) and every query. `app_database.g.dart` is generated and committed. Schema snapshots live in `drift_schemas/`. |
| Backend | `lib/core/backend/` | `PodcastBackend` contract, with `PinepodsBackend` as its HTTP implementation. |
| Sync | `lib/core/sync/` | `sync_engine` (outbox then pull), `queue_sync` and `playback_sync` (conflict rules), `background_sync` (WorkManager / BGTasks). |
| Downloads | `lib/core/downloads/` | `DownloadManager`, rules, file store (IO and web stubs). |
| Preferences | `lib/core/app_preferences.dart` | Theme mode (shared_preferences). Most other preferences live in Drift tables. |
| Diagnostics | `lib/core/diagnostics/` | Sentry configuration with a field allowlist. |

## Features (`lib/features/`)

| Folder | Screens / widgets |
| --- | --- |
| `shell/` | `AppShell`: bottom `NavigationBar` under 840 px, `NavigationRail` above; Alt+1–5 shortcuts; refreshes on resume. |
| `onboarding/` | `ConnectScreen` |
| `home/` | `HomeScreen`: greeting, continue-listening hero, filterable all-episodes list, account menu (theme, diagnostics, disconnect). |
| `inbox/` | `InboxScreen` + `inbox_models.dart` (swipe actions, sort, per-podcast overrides). |
| `library/` | `LibraryScreen` (grid/list, folders, sort) + `library_models.dart`. |
| `playlists/` | `PlaylistsScreen` + `PlaylistScreen`: Pinepods smart playlists (read-only; built on the server). Episodes from subscribed podcasts are cached locally so they play and sync normally. Demo mode has three built-in rule playlists. |
| `queue/` | `QueueScreen` (reorderable, server-synced). |
| `search/` | `SearchScreen` (Pinepods discovery via Podcast Index / iTunes). |
| `details/` | `PodcastDetailScreen` **and** `EpisodeDetailScreen` (same file). |
| `player/` | `PlayerBar` (mini + full player sheet), `PlayerController` (UI façade), `PodpineAudioHandler` (just_audio + audio_service), `playback_options`. |
| `downloads/` | Download settings and storage management screens. |
| `developer/` | Background sync status / diagnostics screen. |
| `shared/` | `EpisodeTile`, `Artwork` (network image or generated initial), `MultiSelect`, `LinkifiedText`. |

## Styling

`lib/core/theme.dart` defines `PodpineTheme` (light and dark). See
[ui/README.md](ui/README.md) for the audit of how consistently it is used.

## Localization

Strings live in `lib/l10n/app_en.arb`; `flutter gen-l10n` (run automatically
by `flutter pub get` because `generate: true`) writes
`lib/l10n/generated/`. Use `context.l10n` from `lib/core/l10n.dart`.

## Platform notes

- The **web** build uses `web/sqlite3.wasm` + `web/drift_worker.js` for Drift,
  and needs CORS on the Pinepods server.
- **Android** signing for CI comes from repository secrets. See
  [RELEASE.md](RELEASE.md). `.secrets/` is git-ignored; never commit it.
- CI pins **Flutter 3.44.9** and runs `flutter analyze --fatal-infos`. On
  Flutter ≥ 3.47, `package:flutter/material.dart` and the `Global*Localizations`
  delegates are deprecated in favor of `material_ui` / `cupertino_ui`, giving
  37 infos. Bumping CI's Flutter version therefore requires that migration
  first.
