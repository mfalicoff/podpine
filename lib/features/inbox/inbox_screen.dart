import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/downloads/download_actions.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../providers.dart';
import '../shared/artwork.dart';
import '../shared/episode_tile.dart';
import '../shared/multi_select.dart';
import 'inbox_models.dart';

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  InboxFilter _filter = InboxFilter.all;
  InboxSort _sort = InboxSort.newest;
  final _selection = MultiSelectionController();

  @override
  Widget build(BuildContext context) {
    final database = ref.watch(databaseProvider);
    final app = ref.watch(appControllerProvider);
    final unread = ref.watch(inboxUnreadCountProvider).valueOrNull ?? 0;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: app.refreshFromUser,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SectionHeading(
                [
                  if (unread > 0) context.l10n.sectionNewCount(unread),
                  _sort.label(context),
                ].join(' — '),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: context.l10n.inboxSettings,
                      onPressed: _editGlobalSwipeSettings,
                      icon: const Icon(Icons.swipe_rounded),
                    ),
                    if (!_selection.isActive)
                      IconButton(
                        tooltip: context.l10n.selectEpisodes,
                        onPressed: () => setState(_selection.begin),
                        icon: const Icon(Icons.checklist_rounded),
                      ),
                    PopupMenuButton<InboxSort>(
                      tooltip: context.l10n.sortInbox,
                      initialValue: _sort,
                      onSelected: (sort) => setState(() => _sort = sort),
                      itemBuilder: (_) => InboxSort.values
                          .map(
                            (sort) => PopupMenuItem(
                              value: sort,
                              child: Text(sort.label(context)),
                            ),
                          )
                          .toList(),
                      icon: const Icon(Icons.sort_rounded),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Row(
                  children: InboxFilter.values
                      .map(
                        (filter) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(filter.label(context)),
                            selected: _filter == filter,
                            onSelected: (_) => setState(() => _filter = filter),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
            StreamBuilder<List<EpisodeRecord>>(
              stream: database.watchInbox(filter: _filter, sort: _sort),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return SliverFillRemaining(
                    child: EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: context.l10n.inboxUnavailable,
                      body: context.l10n.pullToTryAgain,
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const SliverFillRemaining(
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final episodes = snapshot.data!;
                _selection.retain(episodes.map((episode) => episode.id));
                if (episodes.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.inbox_outlined,
                      title: _filter == InboxFilter.all
                          ? context.l10n.inboxZero
                          : context.l10n.noMatchingEpisodes,
                      body: _filter == InboxFilter.all
                          ? context.l10n.inboxZeroBody
                          : context.l10n.inboxNoMatchBody,
                    ),
                  );
                }
                return SliverMainAxisGroup(
                  slivers: [
                    if (_selection.isActive)
                      SliverToBoxAdapter(
                        child: MultiSelectToolbar(
                          selectedCount: _selection.count,
                          totalCount: episodes.length,
                          onClose: () => setState(_selection.clear),
                          onSelectRange: (range) => setState(
                            () => _selection.selectRange(
                              episodes.map((episode) => episode.id).toList(),
                              range,
                            ),
                          ),
                          actions: _episodeActions(episodes),
                        ),
                      ),
                    SliverList.builder(
                      itemCount: episodes.length,
                      itemBuilder: (_, index) =>
                          _buildInboxEpisode(database, episodes[index]),
                    ),
                  ],
                );
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],
        ),
      ),
    );
  }

  Widget _buildInboxEpisode(AppDatabase database, EpisodeRecord episode) =>
      FutureBuilder<InboxSwipePreferences>(
        future: database.resolvedInboxSwipePreferences(episode.podcastId),
        initialData: const InboxSwipePreferences(),
        builder: (context, snapshot) {
          final preferences = snapshot.data ?? const InboxSwipePreferences();
          return Dismissible(
            key: ValueKey('inbox-${episode.id}'),
            direction: _selection.isActive
                ? DismissDirection.none
                : DismissDirection.horizontal,
            background: _SwipeBackground(
              action: preferences.right,
              alignment: Alignment.centerLeft,
            ),
            secondaryBackground: _SwipeBackground(
              action: preferences.left,
              alignment: Alignment.centerRight,
            ),
            confirmDismiss: (direction) async {
              final action = direction == DismissDirection.startToEnd
                  ? preferences.right
                  : preferences.left;
              await _performAction(episode, action);
              return action == InboxSwipeAction.remove;
            },
            child: EpisodeTile(
              episode: episode,
              selectionMode: _selection.isActive,
              selected: _selection.contains(episode.id),
              onLongPress: () => setState(() => _selection.start(episode.id)),
              onSelected: () => setState(() => _selection.toggle(episode.id)),
              onRemoveFromInbox: () => _performAction(
                episode,
                InboxSwipeAction.remove,
                markRemovedAsPlayed: false,
              ),
            ),
          );
        },
      );

  List<MultiSelectAction> _episodeActions(List<EpisodeRecord> episodes) => [
    ...EpisodeBulkAction.values.map(
      (action) => MultiSelectAction(
        label: action.label(context),
        icon: action.icon,
        onSelected: () => _runBulkAction(episodes, action),
      ),
    ),
    if (_selection.count == 1)
      MultiSelectAction(
        label: context.l10n.podcastSwipeSettings,
        icon: Icons.tune_rounded,
        onSelected: () async {
          final selected = _selection.selectedItems(
            episodes,
            (episode) => episode.id,
          );
          if (selected.isNotEmpty) {
            await _editPodcastSwipeSettings(selected.single);
          }
        },
      ),
  ];

  Future<void> _runBulkAction(
    List<EpisodeRecord> episodes,
    EpisodeBulkAction action,
  ) async {
    final selected = _selection.selectedItems(
      episodes,
      (episode) => episode.id,
    );
    final result = await performEpisodeBulkAction(ref, selected, action);
    if (!mounted) return;
    setState(_selection.clear);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(bulkActionMessage(context, action, result))),
    );
  }

  Future<void> _performAction(
    EpisodeRecord episode,
    InboxSwipeAction action, {
    bool? markRemovedAsPlayed,
  }) async {
    final app = ref.read(appControllerProvider);
    final wasQueued = episode.queued;
    final wasCompleted = episode.completed;
    final wasDownloaded = episode.downloaded;
    var markedPlayedOnRemove = false;
    switch (action) {
      case InboxSwipeAction.queue:
        wasQueued
            ? await app.removeFromQueue(episode)
            : await app.addToQueue(episode);
      case InboxSwipeAction.remove:
        markedPlayedOnRemove = await app.removeFromInbox(
          episode,
          markAsPlayed: markRemovedAsPlayed,
        );
      case InboxSwipeAction.togglePlayed:
        await app.setCompleted(episode, !wasCompleted);
      case InboxSwipeAction.download:
        wasDownloaded
            ? await ref.read(downloadManagerProvider).delete(episode.id)
            : await startDownloadWithCellularConfirmation(
                context,
                ref,
                episode,
              );
      case InboxSwipeAction.playNext:
        await app.addToQueue(episode, next: true);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          persist: false,
          content: Text(
            action == InboxSwipeAction.remove && markedPlayedOnRemove
                ? context.l10n.removedFromInboxMarkedPlayed
                : action.feedbackLabel(context, episode),
          ),
          action: SnackBarAction(
            label: context.l10n.undo,
            onPressed: () async {
              switch (action) {
                case InboxSwipeAction.queue:
                  wasQueued
                      ? await app.addToQueue(episode)
                      : await app.removeFromQueue(episode);
                case InboxSwipeAction.remove:
                  await app.restoreToInbox(
                    episode,
                    restoreAsUnplayed: markedPlayedOnRemove,
                  );
                case InboxSwipeAction.togglePlayed:
                  await app.setCompleted(episode, wasCompleted);
                case InboxSwipeAction.download:
                  wasDownloaded
                      ? await startDownloadWithCellularConfirmation(
                          context,
                          ref,
                          episode,
                        )
                      : await ref
                            .read(downloadManagerProvider)
                            .delete(episode.id);
                case InboxSwipeAction.playNext:
                  wasQueued
                      ? await app.addToQueue(episode)
                      : await app.removeFromQueue(episode);
              }
            },
          ),
        ),
      );
  }

  Future<void> _editGlobalSwipeSettings() async {
    final database = ref.read(databaseProvider);
    final current = await database.inboxSwipePreferences();
    if (!mounted) return;
    var left = current.left;
    var right = current.right;
    var markRemovedAsPlayed = current.markRemovedAsPlayed;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.l10n.inboxSettings),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ActionDropdown(
                label: context.l10n.swipeLeft,
                value: left,
                onChanged: (value) => setDialogState(() => left = value),
              ),
              const SizedBox(height: 12),
              _ActionDropdown(
                label: context.l10n.swipeRight,
                value: right,
                onChanged: (value) => setDialogState(() => right = value),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.l10n.markRemovedAsPlayed),
                subtitle: Text(context.l10n.markRemovedAsPlayedBody),
                value: markRemovedAsPlayed,
                onChanged: (value) =>
                    setDialogState(() => markRemovedAsPlayed = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await database.setInboxSwipePreferences(
        InboxSwipePreferences(
          left: left,
          right: right,
          markRemovedAsPlayed: markRemovedAsPlayed,
        ),
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _editPodcastSwipeSettings(EpisodeRecord episode) async {
    final database = ref.read(databaseProvider);
    final current = await database.podcastInboxOverride(episode.podcastId);
    if (!mounted) return;
    var left = current.left?.name ?? 'global';
    var right = current.right?.name ?? 'global';
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.l10n.podcastSwipes(episode.podcastTitle)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _OverrideDropdown(
                label: context.l10n.swipeLeft,
                value: left,
                onChanged: (value) => setDialogState(() => left = value),
              ),
              const SizedBox(height: 12),
              _OverrideDropdown(
                label: context.l10n.swipeRight,
                value: right,
                onChanged: (value) => setDialogState(() => right = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await database.setPodcastInboxOverride(
        episode.podcastId,
        PodcastInboxOverride(
          left: left == 'global' ? null : InboxSwipeAction.parse(left),
          right: right == 'global' ? null : InboxSwipeAction.parse(right),
        ),
      );
      if (mounted) setState(() {});
    }
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.action, required this.alignment});

  final InboxSwipeAction action;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    final (background, foreground) = action.colors(tokens);
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      color: background,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(action.icon, color: foreground),
          const SizedBox(height: 4),
          Text(
            action.label(context).toUpperCase(),
            style: tokens.mono(weight: FontWeight.w600, color: foreground),
          ),
        ],
      ),
    );
  }
}

class _ActionDropdown extends StatelessWidget {
  const _ActionDropdown({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final InboxSwipeAction value;
  final ValueChanged<InboxSwipeAction> onChanged;

  @override
  Widget build(BuildContext context) =>
      DropdownButtonFormField<InboxSwipeAction>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: InboxSwipeAction.values
            .map(
              (action) => DropdownMenuItem(
                value: action,
                child: Text(action.label(context)),
              ),
            )
            .toList(),
        onChanged: (value) {
          if (value != null) onChanged(value);
        },
      );
}

class _OverrideDropdown extends StatelessWidget {
  const _OverrideDropdown({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    items: [
      DropdownMenuItem(
        value: 'global',
        child: Text(context.l10n.useGlobalDefault),
      ),
      ...InboxSwipeAction.values.map(
        (action) => DropdownMenuItem(
          value: action.name,
          child: Text(action.label(context)),
        ),
      ),
    ],
    onChanged: (value) {
      if (value != null) onChanged(value);
    },
  );
}

extension on InboxFilter {
  String label(BuildContext context) => switch (this) {
    InboxFilter.all => context.l10n.filterAll,
    InboxFilter.downloaded => context.l10n.filterDownloaded,
  };
}

extension on InboxSort {
  String label(BuildContext context) => switch (this) {
    InboxSort.newest => context.l10n.sortNewestDiscovered,
    InboxSort.oldest => context.l10n.sortOldestDiscovered,
    InboxSort.podcast => context.l10n.podcast,
  };
}

extension on InboxSwipeAction {
  String label(BuildContext context) => switch (this) {
    InboxSwipeAction.queue => context.l10n.queue,
    InboxSwipeAction.remove => context.l10n.swipeRemove,
    InboxSwipeAction.togglePlayed => context.l10n.swipeTogglePlayed,
    InboxSwipeAction.download => context.l10n.download,
    InboxSwipeAction.playNext => context.l10n.playNext,
  };

  IconData get icon => switch (this) {
    InboxSwipeAction.queue => Icons.queue_music_rounded,
    InboxSwipeAction.remove => Icons.inbox_outlined,
    InboxSwipeAction.togglePlayed => Icons.done_all_rounded,
    InboxSwipeAction.download => Icons.download_rounded,
    InboxSwipeAction.playNext => Icons.playlist_play_rounded,
  };

  (Color, Color) colors(PodpineTokens t) => switch (this) {
    InboxSwipeAction.remove => (t.danger, t.paper),
    InboxSwipeAction.togglePlayed => (t.wash, t.ink),
    InboxSwipeAction.download => (t.panelRaised, t.onPanel),
    InboxSwipeAction.queue || InboxSwipeAction.playNext => (t.ink, t.paper),
  };

  String feedbackLabel(BuildContext context, EpisodeRecord episode) {
    final l10n = context.l10n;
    return switch (this) {
      InboxSwipeAction.queue =>
        episode.queued ? l10n.removedFromQueue : l10n.addedToQueue,
      InboxSwipeAction.remove => l10n.removedFromInbox,
      InboxSwipeAction.togglePlayed =>
        episode.completed ? l10n.markedUnplayed : l10n.markedPlayed,
      InboxSwipeAction.download =>
        episode.downloaded ? l10n.downloadDeleted : l10n.downloadRequested,
      InboxSwipeAction.playNext => l10n.movedToPlayNext,
    };
  }
}
