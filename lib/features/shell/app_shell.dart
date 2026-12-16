import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../providers.dart';
import '../inbox/inbox_screen.dart';
import '../library/library_screen.dart';
import '../playlists/playlists_screen.dart';
import '../player/player_bar.dart';
import '../queue/up_next_screen.dart';
import '../search/search_screen.dart';
import '../settings/api_key_dialog.dart';
import '../settings/settings_screen.dart';

/// Direction A shell: three typeset sections across the top, and a black
/// bottom bar that holds playback, Find and Settings.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  /// Content never grows wider than a comfortable reading column.
  static const maxContentWidth = 760.0;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  final _index = ValueNotifier<int>(0);

  /// Pages open in this navigator, above the bottom bar, so what is playing
  /// stays in view everywhere except the full player.
  final _navigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _index.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final app = ref.read(appControllerProvider);
    final lastSync = app.lastSyncedAt;
    if (lastSync != null &&
        DateTime.now().difference(lastSync) < const Duration(minutes: 1)) {
      return;
    }
    unawaited(app.refresh(silent: true));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(downloadManagerProvider);
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];
    return Scaffold(
      body: CallbackShortcuts(
        bindings: {
          for (var index = 0; index < _Sections._pages.length; index++)
            SingleActivator(digits[index], alt: true): () => _select(index),
          const SingleActivator(LogicalKeyboardKey.digit5, alt: true): () =>
              openFind(_navigatorKey.currentContext ?? context),
        },
        child: Focus(
          autofocus: true,
          child: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: NavigatorPopHandler<Object?>(
              onPopWithResult: (_) => _navigatorKey.currentState?.maybePop(),
              child: Navigator(
                key: _navigatorKey,
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => _Sections(index: _index, onSelected: _select),
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomBar(navigatorKey: _navigatorKey),
    );
  }

  /// Switching sections also closes any page opened over them.
  void _select(int value) {
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    _index.value = value;
  }
}

/// The section tabs and the selected section: the shell navigator's first
/// page, so it watches its own state rather than the shell's.
class _Sections extends ConsumerWidget {
  const _Sections({required this.index, required this.onSelected});

  final ValueListenable<int> index;
  final ValueChanged<int> onSelected;

  static const _pages = [
    UpNextScreen(),
    InboxScreen(),
    LibraryScreen(),
    PlaylistsScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final tokens = PodpineTokens.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: index,
      builder: (context, selected, _) => Material(
        color: tokens.paper,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _Column(
                alignment: Alignment.centerLeft,
                child: SectionTabs(
                  selectedIndex: selected,
                  onSelected: onSelected,
                ),
              ),
              if (app.busy)
                LinearProgressIndicator(minHeight: 2, color: tokens.signal)
              else
                const SizedBox(height: 2),
              if (app.error != null)
                _Column(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            app.error!,
                            style: tokens.mono(color: tokens.danger),
                          ),
                        ),
                        if (app.authRejected)
                          TextButton(
                            onPressed: () => showApiKeyDialog(context),
                            child: Text(context.l10n.updateApiKey),
                          ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: _Column(
                  child: IndexedStack(index: selected, children: _pages),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens Discover, the only place to add podcasts.
void openFind(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => Scaffold(appBar: AppBar(), body: const SearchScreen()),
  ),
);

class _Column extends StatelessWidget {
  const _Column({required this.child, this.alignment});
  final Widget child;

  /// Where a narrower child sits inside the column.
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppShell.maxContentWidth),
      child: alignment == null
          ? child
          : Align(alignment: alignment!, child: child),
    ),
  );
}

/// Up next / Inbox / Library / Playlists, typeset as large words. The inactive ones
/// fade back; Inbox carries its new-episode count in signal orange.
class SectionTabs extends ConsumerWidget {
  const SectionTabs({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tokens = PodpineTokens.of(context);
    final unread = ref.watch(inboxUnreadCountProvider).valueOrNull ?? 0;
    final labels = [l10n.upNext, l10n.inbox, l10n.library, l10n.playlists];
    final style = Theme.of(context).textTheme.headlineMedium!;
    return Semantics(
      container: true,
      label: l10n.navigationLabel,
      explicitChildNodes: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < labels.length; index++)
              Semantics(
                sortKey: OrdinalSortKey(index.toDouble()),
                button: true,
                selected: index == selectedIndex,
                label: labels[index],
                value: index == 1 && unread > 0
                    ? l10n.sectionNewCount(unread)
                    : null,
                excludeSemantics: true,
                child: InkWell(
                  onTap: () => onSelected(index),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            labels[index],
                            style: style.copyWith(
                              color: index == selectedIndex
                                  ? tokens.ink
                                  : tokens.dim,
                            ),
                          ),
                          if (index == 1 && unread > 0)
                            Padding(
                              padding: const EdgeInsets.only(left: 2, top: 1),
                              child: Text(
                                unread > 99 ? '99+' : '$unread',
                                style: tokens.mono(
                                  size: 12,
                                  weight: FontWeight.w600,
                                  color: tokens.signal,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The black bar: what is playing, then Find and the avatar for Settings.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, this.navigatorKey});

  /// The shell's navigator: Find and Settings open above this bar.
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    final l10n = context.l10n;
    return Material(
      color: tokens.panel,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _Column(child: PlayerBar()),
            _Column(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 6),
                child: Row(
                  children: [
                    Semantics(
                      sortKey: const OrdinalSortKey(3),
                      child: TextButton.icon(
                        onPressed: () =>
                            openFind(navigatorKey?.currentContext ?? context),
                        style: TextButton.styleFrom(
                          foregroundColor: tokens.onPanel,
                        ),
                        icon: const Icon(Icons.search_rounded, size: 20),
                        label: Text(
                          l10n.find.toUpperCase(),
                          semanticsLabel: l10n.findPodcasts,
                          style: tokens.mono(
                            size: 12,
                            weight: FontWeight.w600,
                            color: tokens.onPanel,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Semantics(
                      sortKey: const OrdinalSortKey(4),
                      child: IconButton(
                        tooltip: l10n.settings,
                        onPressed: () =>
                            Navigator.of(
                              navigatorKey?.currentContext ?? context,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SettingsScreen(),
                              ),
                            ),
                        icon: CircleAvatar(
                          radius: 15,
                          backgroundColor: tokens.panelRaised,
                          child: Icon(
                            Icons.person_outline_rounded,
                            size: 18,
                            color: tokens.onPanel,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
