import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/l10n.dart';
import '../../providers.dart';
import '../shared/artwork.dart';
import '../shared/episode_tile.dart';
import '../shared/multi_select.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  _EpisodeFilter _filter = _EpisodeFilter.all;
  final _selection = MultiSelectionController();

  @override
  Widget build(BuildContext context) {
    final episodes = ref.watch(episodesProvider);
    final app = ref.watch(appControllerProvider);
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: app.refreshFromUser,
        child: CustomScrollView(
          slivers: [
            ...episodes.when(
              data: (items) => _content(context, ref, items),
              loading: () => [
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (_, _) => [
                SliverFillRemaining(
                  child: EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: context.l10n.libraryUnavailable,
                    body: context.l10n.pullToRetry,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    WidgetRef ref,
    List<EpisodeRecord> episodes,
  ) {
    if (episodes.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.podcasts_rounded,
            title: context.l10n.libraryReady,
            body: context.l10n.discoverFirstSubscription,
          ),
        ),
      ];
    }
    final filtered = episodes.where(_filter.matches).toList();
    _selection.retain(filtered.map((episode) => episode.id));
    return [
      SliverToBoxAdapter(
        child: SectionHeading(
          context.l10n.allEpisodes,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_selection.isActive)
                IconButton(
                  tooltip: context.l10n.selectEpisodes,
                  onPressed: () => setState(_selection.begin),
                  icon: const Icon(Icons.checklist_rounded),
                ),
              TextButton.icon(
                onPressed: () =>
                    ref.read(appControllerProvider).refreshFromUser(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.l10n.refresh),
              ),
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(
            children: _EpisodeFilter.values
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
                .toList(growable: false),
          ),
        ),
      ),
      if (_selection.isActive)
        SliverToBoxAdapter(
          child: MultiSelectToolbar(
            selectedCount: _selection.count,
            totalCount: filtered.length,
            onClose: () => setState(_selection.clear),
            onSelectRange: (range) => setState(
              () => _selection.selectRange(
                filtered.map((episode) => episode.id).toList(),
                range,
              ),
            ),
            actions: _episodeActions(context, filtered),
          ),
        ),
      if (filtered.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: EmptyState(
              icon: Icons.filter_alt_off_outlined,
              title: context.l10n.noMatchingEpisodes,
              body: context.l10n.chooseAnotherFilter,
            ),
          ),
        )
      else
        SliverList.builder(
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final episode = filtered[index];
            return EpisodeTile(
              episode: episode,
              selectionMode: _selection.isActive,
              selected: _selection.contains(episode.id),
              onLongPress: () => setState(() => _selection.start(episode.id)),
              onSelected: () => setState(() => _selection.toggle(episode.id)),
            );
          },
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 28)),
    ];
  }

  List<MultiSelectAction> _episodeActions(
    BuildContext context,
    List<EpisodeRecord> episodes,
  ) => EpisodeBulkAction.values
      .where((action) => action != EpisodeBulkAction.removeFromInbox)
      .map(
        (action) => MultiSelectAction(
          label: action.label(context),
          icon: action.icon,
          onSelected: () => _runAction(episodes, action),
        ),
      )
      .toList(growable: false);

  Future<void> _runAction(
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
}

enum _EpisodeFilter {
  all,
  unplayed,
  played,
  downloaded,
  queued;

  String label(BuildContext context) => switch (this) {
    _EpisodeFilter.all => context.l10n.filterAll,
    _EpisodeFilter.unplayed => context.l10n.filterUnplayed,
    _EpisodeFilter.played => context.l10n.filterPlayed,
    _EpisodeFilter.downloaded => context.l10n.filterDownloaded,
    _EpisodeFilter.queued => context.l10n.filterQueued,
  };

  bool matches(EpisodeRecord episode) => switch (this) {
    _EpisodeFilter.all => true,
    _EpisodeFilter.unplayed => !episode.completed,
    _EpisodeFilter.played => episode.completed,
    _EpisodeFilter.downloaded => episode.downloaded,
    _EpisodeFilter.queued => episode.queued,
  };
}
