# UI review: December 2026

A screen-by-screen audit of Podpine's current interface, written to plan the
UI rebuild. Every image below is generated from the real widgets and the demo
library by [`test/ui_review/screenshots_test.dart`](../../test/ui_review/screenshots_test.dart),
so it can be re-run after each change to compare before and after.

## Regenerating screenshots

```sh
# Android look: Roboto everywhere, which is what Android users see today
flutter test test/ui_review --update-goldens --dart-define=SCREENSHOTS=true

# iOS look: loads Georgia from macOS, which the theme requests by name
flutter test test/ui_review --update-goldens \
  --dart-define=SCREENSHOTS=true --dart-define=SCREENSHOT_LOOK=ios
```

The images land in `screenshots/before/android/` and `screenshots/before/ios/` (light,
dark, tablet and 200% text). Without `SCREENSHOTS` the suite is skipped, so
it never runs in CI and never fails because of font rasterization.

> The existing goldens in `test/goldens/` cover only the empty shell, and
> they render text as solid boxes. They check layout but not appearance.

## Summary

The visual foundation is good: a coherent pine/cream/gold palette, generous
spacing, legible lists, and solid accessibility work (semantics, ordered
focus, keyboard shortcuts, WCAG contrast tests). The problems are mostly
**consistency and information architecture**, not aesthetics:

1. Typography differs by platform because the fonts are never bundled.
2. Two different list-row designs and three header patterns are in use.
3. The navigation and settings model is scattered: five tabs, two of which
   overlap, and settings spread across four entry points.
4. Several key actions are icon-only, with no label.
5. The demo library lacks artwork and audio, so playback, downloads and
   artwork can't be reviewed in it.

## Bugs found and fixed in this pass

| Bug | Fix | Test |
| --- | --- | --- |
| Opening a podcast with no feed URL crashed its detail page (`Bad state: Too many elements`) once two subscriptions lacked a feed URL. Every demo podcast hit this, and so can Pinepods data. | `podcastByFeedUrl` ignores empty URLs and tolerates duplicates. Library podcasts without a feed URL now resolve by local id. | `test/ui_regressions_test.dart` |
| The rewind button showed a **10** icon but skipped **15 s**, the same as its screen-reader label and the lock-screen control. | A new `SkipIcon` draws the real interval; the intervals live in one pair of constants. | `test/ui_regressions_test.dart` |

## Design system as built

| Token | Today | Notes |
| --- | --- | --- |
| Color | `PodpineTheme`: pine `#173F35`, fern, cream `#F6F4EE`, coral, ink, and a gold accent `#F3C969` used only in widgets | 15 more raw `Color(0x…)` literals in feature code (home, inbox, artwork, connect). Gold is not part of the theme. |
| Type | `fontFamily: 'Georgia'` for everything, `'sans-serif'` for labels | **Neither font is bundled.** On Android, Georgia doesn't exist, so the whole app falls back to Roboto. On iOS, headings *and body text* render in Georgia while labels fall back to SF. Same build, two identities. |
| Radius | 4, 12, 16, 19, 20, 22, 99 | No scale; cards are 22, inputs 16, the hero card 20. |
| Spacing | Ad-hoc `EdgeInsets.fromLTRB` per screen (10+ distinct combinations) | Page gutters vary between 18, 20 and 24. |
| Font sizes | Theme sizes plus literal 10/11/12 in feature code | Literal sizes bypass `textTheme`. |

| Android (Roboto fallback) | iOS (Georgia) |
| --- | --- |
| ![](screenshots/before/android/home_now_playing_light.png) | ![](screenshots/before/ios/home_now_playing_light.png) |

## Screen by screen

### Connect
![](screenshots/before/android/connect_light.png)

Strongest screen: clear promise, two fields, one primary action and a demo
escape hatch. Minor issues: nothing explains where to find an API key (the
README does, but the app doesn't), and the large gap above the logo
wastes the top third on small phones.

### Home
![](screenshots/before/android/home_light.png)

- "Continue listening" repeats the first row of "All episodes" directly
  below it.
- "All episodes" is effectively a second inbox. Home, Inbox and Queue all
  answer "what should I play next?", which blurs the tabs.
- The header mixes an icon-only selection button with a text "Refresh"
  button. On mobile, pull-to-refresh is expected; a visible Refresh button
  is noise.
- The filter chips scroll off-screen ("Queued" is hidden on phones) with no
  affordance that more exist.
- At 200% text the greeting takes half the viewport and the content barely
  starts above the fold. See `screenshots/before/android/home_text200_light.png`.

### Inbox
![](screenshots/before/android/inbox_light.png)

- Three unlabeled header icons (swipe settings, select, sort). The swipe
  icon in particular is hard to identify.
- Triage relies on swipe gestures you can't see; rows look identical to Home
  rows, so nothing says "this needs a decision".
- In the demo, 4 seeded inbox items show as 1 (queued and played items are
  hidden). That is correct, but the empty space reads as broken. The empty
  and near-empty states need a stronger design.

### Library
![](screenshots/before/android/library_light.png)

- The folder ("move to") button is clipped by the card's rounded corner, so
  it reads as a rendering glitch.
- Unplayed counts use red error-colored badges on every podcast. Red reads
  as an alarm; unplayed counts are informational.
- At two columns, three podcasts take a full screen. A long library needs a
  denser grid or a list option (the preferences exist; the default is roomy).

### Queue
![](screenshots/before/android/queue_light.png)

- The position number and drag handle (`1 =`) sit in a gutter that looks
  detached from the row.
- Sort and select are unlabeled icons next to a labeled "Play queue" button,
  so the header has two visual weights.
- No total remaining time, which is what people want from a queue.

### Search (Discover)
![](screenshots/before/android/search_light.png)

- The provider dropdown gets as much visual weight as the search field,
  although most people will never change it. It belongs behind a filter.
- The submit arrow duplicates the keyboard's search action.
- The tab is labeled "Search" but the page title is "Discover".

### Podcast detail
![](screenshots/before/android/podcast_detail_light.png)

- **Different design language from the rest of the app**: episode rows are
  white cards with chevrons instead of the shared `EpisodeTile`, and their
  artwork is generated from the *episode* title ("T", "A") instead of using
  the podcast's art.
- The podcast title uses regular weight while every other title is bold.
- "Subscribed" is the most prominent button on the page but is a state, not
  an action. Unsubscribe is the action, and it's hidden behind it.
- "42 episodes" is styled like a button but does nothing; "42 total" sits
  above a list of 2 when offline, with no "showing cached episodes" note.

### Episode detail
![](screenshots/before/android/episode_detail_light.png)

- The Play button only appears when the episode has an audio URL. Demo
  episodes don't have one, so the page offers Download but not Play. That's
  correct, but there's no explanation when an episode can't play.
- No queue or mark-played actions here. Those live only in the row's
  overflow menu.
- Artwork again uses the episode title's initial, not the podcast's.

### Player
| Mini player | Full player |
| --- | --- |
| ![](screenshots/before/android/home_now_playing_light.png) | ![](screenshots/before/android/player_full_light.png) |

- The full player is a bottom sheet that leaves the app chrome visible
  above it. A full-screen route would give the artwork and controls room.
- Speed and silence-skip appear twice: as status chips (`1.0×`, `Off`) and
  as buttons (`Speed`, `Silence`). One control per setting is enough.
- No previous/next, no "up next" peek, no chapter jump from the main
  controls, even though the handler supports queue navigation.

### Tablet and desktop
![](screenshots/before/android/tablet_home_light.png)

The rail works, but content stretches edge to edge at 1280 px: the hero
card's progress bar spans about 1,800 physical pixels and the row menus sit
far from their titles. Wide layouts need a max content width or a two-pane
layout (list + detail).

### Dark mode
| Home | Player |
| --- | --- |
| ![](screenshots/before/android/home_dark.png) | ![](screenshots/before/android/player_full_dark.png) |

Dark mode is well executed overall. The account avatar keeps its light
container, which glows against the dark header.

## Redesign status (Direction A, "Editorial")

Design: https://claude.ai/artifact/CtinRGs2qjDg5X5WLJqS2Y (page "A").
Screenshots of the new UI are in `screenshots/android` and `screenshots/ios`;
the audit below refers to the old UI, kept in `screenshots/before`.

Done on `redesign/editorial`:

- Fonts: Bricolage Grotesque (display) and IBM Plex Mono (metadata), bundled
  under `assets/fonts` with their OFL licenses.
- Theme: `PodpineTheme` + `PodpineTokens` (paper, ink, signal, graphite, dim,
  rule, panel). Signal orange is reserved for playback and new counts.
- Shell: Up next / Inbox / Library section tabs, black bottom bar with the
  mini player, Find (Discover) and Settings. Alt+1–3 switch sections, Alt+4
  opens Find. Content is capped at 760px on wide screens.
- Up next: now playing (or continue listening) hero, numbered reorderable
  queue, and an "All episodes" link to the old filtered feed.
- Shared: ruled `EpisodeTile` with mono metadata, square typeset covers for
  missing artwork, mono `SectionHeading`, Settings screen.
- At 150%+ text, covers step aside so titles never break mid-word.

- Second pass: Inbox (mono summary heading, editorial swipe colors), Library
  (flat cover grid, signal "N new", folder headings), Podcast page (large
  cover and title, pill subscribe, ruled episode list), Episode detail (Up
  next-style hero, mono status line, ruled chapters), full player
  (left-aligned, one mono status line, signal transport), Discover (ruled
  results), Settings (adds automatic downloads and storage), onboarding
  buttons, multi-select toolbar (inverted black bar), and dark-mode text
  colors on the background sync screen.

Still open: the full player is a bottom sheet, not a route; list-detail panes
on tablet; demo episodes have no audio, so play actions are hidden in the
demo's episode detail.

## Rebuild plan

Ordered so that each step makes the next one cheaper.

1. **Foundations.** Bundle fonts (one serif for display, one sans for UI,
   for example Fraunces + Inter, both OFL) and register them in `pubspec.yaml`. Move
   gold and every raw color into `PodpineTheme`, and add spacing and radius
   tokens as a `ThemeExtension`. Delete the literal font sizes.
2. **One row component.** Make `EpisodeTile` the only episode row, with
   variants (compact, queue with handle, inbox with triage affordance), and
   replace the podcast-detail cards with it. Artwork falls back to the
   *podcast* art.
3. **One page header.** A shared header with title, optional subtitle, and
   an action slot with labeled overflow, replacing the three current patterns.
4. **Information architecture.** Decide the job of each tab. One option:
   *Home* = continue listening + latest; *Inbox* = triage; *Library*;
   *Queue*; and Search moves into Library or Home. Collect theme, downloads,
   inbox, playback defaults and diagnostics into one **Settings** screen.
5. **Player.** Full-screen route, queue peek, previous/next, chapters, one
   control per setting.
6. **Wide layouts.** Max content width, then list-detail panes on tablet and
   web.
7. **Demo library.** Add artwork, real (public-domain) audio URLs and more
   episodes so the demo exercises playback, downloads and long lists.

Re-run the screenshot harness after each step and keep the diffs in the PR.
