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
connected        -> AppShell (section tabs + now-playing bar)
```

`AppController.initialize` only reads the stored credentials; the first
refresh runs in the background, so the saved library shows at once.

Navigation is plain `Navigator.push` with `MaterialPageRoute`. The shell keeps
a nested `Navigator` for pages opened from a section, so the now-playing bar
stays on screen; the full player is pushed on the root navigator.

## State and data

| Piece | File | Role |
| --- | --- | --- |
| Providers | `lib/providers.dart` | Every Riverpod provider. Screens watch Drift streams through these. |
| `AppController` | `lib/app_controller.dart` | Session (connect, demo, update API key, disconnect), refresh, and optimistic mutations (played, position, queue, subscribe). Local first: the database is written, then the server, with the outbox as the fallback. Large (about 1,200 lines): candidate for splitting. |
| `AppDatabase` | `lib/core/database/app_database.dart` | Drift schema (v13) and every query. `app_database.g.dart` is generated and committed. Every schema version needs a snapshot in `drift_schemas/` (`flutter pub run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/`). The native connection is shared across isolates for background sync. |
| Backend | `lib/core/backend/` | `PodcastBackend` contract and optional capabilities (`PlaybackEventBackend`, `BulkEpisodeBackend`, queue control, playlists), with `PinepodsBackend` as the HTTP implementation. See [Pinepods specifics](#pinepods-specifics). |
| Sync | `lib/core/sync/` | `sync_engine` (outbox then pull), `queue_sync` and `playback_sync` (conflict rules), `background_sync` (WorkManager / BGTasks). See [Sync rules](#sync-rules). |
| Downloads | `lib/core/downloads/` | `DownloadManager`, rules, file store (IO and web stubs). See [Downloads](#downloads). |
| Artwork | `lib/core/artwork/` | `ArtworkImage`: an `ImageProvider` with a disk cache; only images that decode are cached. |
| Preferences | `lib/core/app_preferences.dart` | Theme mode (shared_preferences). Most other preferences live in Drift tables. |
| Diagnostics | `lib/core/diagnostics/` | Sentry configuration with a field allowlist. |

## Features (`lib/features/`)

| Folder | Screens / widgets |
| --- | --- |
| `shell/` | `AppShell`: section tabs (Up next, Inbox, Library, Playlists) over a nested navigator, and the bottom bar with the now-playing strip. Alt+1–4 pick a section, Alt+5 opens Find. Refreshes on resume. The error banner offers "Update API key" when the server rejects the key. |
| `onboarding/` | `ConnectScreen` |
| `home/` | `HomeScreen`: the filterable all-episodes list, opened from Up next ("All episodes"). |
| `inbox/` | `InboxScreen` + `inbox_models.dart` (swipe actions, sort, per-podcast overrides). |
| `library/` | `LibraryScreen` (grid/list, folders, sort) + `library_models.dart`. |
| `playlists/` | `PlaylistsScreen` + `PlaylistScreen`: Pinepods smart playlists (read-only; built on the server). Episodes from subscribed podcasts are cached locally so they play and sync normally. Demo mode has three built-in rule playlists. |
| `queue/` | `UpNextScreen` (now playing or continue listening, then the queue) and `QueueScreen` (reorderable, server-synced). |
| `search/` | `SearchScreen` (Pinepods discovery via Podcast Index / iTunes). |
| `details/` | `PodcastDetailScreen` **and** `EpisodeDetailScreen` (same file). |
| `player/` | `PlayerBar` (mini + full player), `PlayerController` (UI façade, resume and save rules), `PodpineAudioHandler` (just_audio + audio_service; applies queue edits in place), `playback_options`. See [Playback rules](#playback-rules). |
| `downloads/` | Download settings and storage management screens. |
| `settings/` | `SettingsScreen` (account, theme, downloads) and the API key dialog. |
| `developer/` | Background sync status screen; listed in Settings in debug builds only. |
| `shared/` | `EpisodeTile`, `Artwork` (network image or generated initial), `MultiSelect`, `LinkifiedText`. |

## Playback rules

- Every start or resume reads the stored row, not a copy held in memory, so
  progress synced from another device is picked up. Finished episodes (or
  ones within 30 s of the end) start again from 0.
- An episode reached by auto-advance, a skip or a headset button seeks to
  its stored position. Until that seek lands (`_pendingResume`), nothing is
  saved for it.
- Playback states that describe another queue item (the new index arrives
  before its media item) never move the current position.
- Positions are saved every 15 s of playing, on pause, on switching and on
  backgrounding: locally first, then sent to the server in order, in the
  background. The routine 15 s saves reach the server at most once a minute
  (`positionUploadInterval`); in between they wait in the outbox.
- A position jump the app did not ask for (lock screen, headset, car) is
  saved as a seek.
- An episode is finished only on a transition into `completed` within 30 s
  of a known end. Finishing removes it from Up next.
- `playEpisode` never pauses; only `toggle` does.

## Battery

- The player ticker runs once a second only in the foreground while playing
  or counting down a sleep timer, every 15 s in the background while
  playing, and not at all otherwise.
- Android buffers 3 to 10 minutes of a stream, so the radio rests between
  refills.
- Power-saving audio (Android, on by default, `AppPreferences`) builds the
  player with audio offload: the audio chip decodes while the processor
  sleeps. It is read once at launch (`powerSavingAudioInUseProvider`).
- Skip silence is on or off. Downloaded episodes are scanned once
  (`AudioLevelScanner`, native, on the `app.podpine.podpine/audio`
  channel) into a `SilenceMap` stored on the download job; the handler then
  jumps over each silence with one timer per silence. This works on iOS and
  alongside offload. Streams fall back to ExoPlayer's own detector on
  Android, which cannot run on offloaded audio, and are not skipped on iOS.
  The controller scans the current and next downloaded episode only.
  Bump `SilenceMap.version` when `SilenceDetector` changes.
- Download rules re-run only when an episode field they read changes, not
  on every position save. Transfer progress is written at most once a
  second.
- Background refresh runs about every 6 hours, on Android only with the
  battery not low.

## Sync rules

- Refresh first flushes the outbox, then pulls. Pulls wait while changes are
  pending, so a change that keeps failing is set aside as failed after 10
  attempts (the outbox can retry it). A 401 keeps every change queued until
  the key is updated.
- One flush at a time per database.
- After the outbox is empty, the server's copy wins: Pinepods sends no
  playback timestamps. Local changes made during the refresh, and local
  rewinds, are kept.
- A direct send supersedes older queued changes of the same kind for that
  episode.
- The first sync puts only the last week of episodes in the Inbox.
- Connecting to a different server or account clears the old cache first.

## Pinepods specifics

- `return_episodes` returns at most 200 rows a page (with a `total`) and only
  the last 30 days; `getEpisodes` pages with `offset`.
- Positions go to `POST /api/data/progress` (timestamped, newest wins), with
  `record_listen_duration` as the fallback for older servers.
- Podcast episodes and YouTube videos are numbered separately on the server.
  Videos get local ids above `PinepodsBackend.youtubeIdOffset` (2^40);
  `serverEpisode` maps back and sets `is_youtube`.
- Naive timestamps from the server are UTC.
- Queue additions send `position: bottom`; "play next" is placed with a
  reorder. Bulk played and bulk queue additions use the `bulk_*` endpoints.
- The server's "downloaded" endpoints make the server keep its own copy;
  phone downloads never call them.

## Downloads

- Jobs store file names, not paths, resolved against the downloads directory
  at use (`DownloadManager.resolvePath`): the iOS container moves on updates.
- Removing a download leaves a hidden `dismissed` row, so automatic rules do
  not fetch it again; starting it by hand clears it.
- Rules skip downloads the listener paused, never prune an episode already
  started, and stop after 8 failed automatic attempts.
- At most three transfers run at once. Wi-Fi-only rules are checked during a
  transfer too.
- Files no job owns are swept at launch. The folder is excluded from iCloud
  and Android backups.

## Styling

`lib/core/theme.dart` defines `PodpineTheme` (light and dark) and the
`PodpineTokens` extension. Signal orange marks sound; use `signalText` (not
`signal`) for orange text on paper, which needs the deeper light-mode shade
for contrast. See [ui/README.md](ui/README.md) for the audit of how
consistently it is used.

## Localization

Strings live in `lib/l10n/app_en.arb`; `flutter gen-l10n` (run automatically
by `flutter pub get` because `generate: true`) writes
`lib/l10n/generated/`. Use `context.l10n` from `lib/core/l10n.dart` in
widgets; code without a `BuildContext` (controllers, the download manager)
uses the `appStrings` helper there.

## Platform notes

- **iOS**: `ios/Runner/PrivacyInfo.xcprivacy` declares the disk-space API
  and Sentry crash data; App Transport Security allows http (feeds, art,
  audio and self-hosted servers). Credentials use the keychain's
  "after first unlock, this device only" class so background refresh works
  while locked. The archive build's dSYM step is `ios/scripts/sentry_dsym.sh`.
- **Android** allows cleartext traffic and excludes downloads and secure
  storage from backups (`res/xml/backup_rules.xml`,
  `data_extraction_rules.xml`).
- The **web** build uses `web/sqlite3.wasm` + `web/drift_worker.js` for Drift,
  and needs CORS on the Pinepods server.
- **Android** signing for CI comes from repository secrets. See
  [RELEASE.md](RELEASE.md). `.secrets/` is git-ignored; never commit it.
- CI pins **Flutter 3.44.9** and runs `flutter analyze --fatal-infos`. On
  Flutter ≥ 3.47, `package:flutter/material.dart` and the `Global*Localizations`
  delegates are deprecated in favor of `material_ui` / `cupertino_ui`, giving
  37 infos. Bumping CI's Flutter version therefore requires that migration
  first.
