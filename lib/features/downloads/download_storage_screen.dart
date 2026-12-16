import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/downloads/download_models.dart';
import '../../core/l10n.dart';
import '../../providers.dart';
import '../shared/multi_select.dart';

class DownloadStorageScreen extends ConsumerStatefulWidget {
  const DownloadStorageScreen({super.key});

  @override
  ConsumerState<DownloadStorageScreen> createState() =>
      _DownloadStorageScreenState();
}

class _DownloadStorageScreenState extends ConsumerState<DownloadStorageScreen> {
  int? _podcastId;
  _PlayedFilter _played = _PlayedFilter.any;
  int? _olderThanDays;
  bool _cleaning = false;
  final _selection = MultiSelectionController();

  DownloadCleanupFilter _filter() => DownloadCleanupFilter(
    podcastId: _podcastId,
    played: _played.value,
    downloadedBefore: _olderThanDays == null
        ? null
        : DateTime.now().toUtc().subtract(Duration(days: _olderThanDays!)),
  );

  Future<void> _cleanup(DownloadStorageSnapshot snapshot) async {
    if (_cleaning) return;
    final matching = snapshot.items.where(_filter().matches).toList();
    if (matching.isEmpty) return;
    final bytes = matching.fold(0, (sum, item) => sum + item.sizeBytes);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.l10n.deleteDownloadsQuestion(matching.length),
        ),
        content: Text(
          dialogContext.l10n.deleteDownloadsBody(formatBytes(bytes)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(dialogContext.l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _cleaning = true);
    final result = await ref
        .read(downloadManagerProvider)
        .cleanupDownloads(_filter());
    if (!mounted) return;
    setState(() => _cleaning = false);
    final skipped = result.skippedUnsafeCount == 0
        ? ''
        : context.l10n.cleanupProtected(result.skippedUnsafeCount);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.l10n.cleanupResult(
            result.deletedCount,
            formatBytes(result.reclaimedBytes),
            skipped,
          ),
        ),
      ),
    );
  }

  Future<void> _deleteOne(DownloadStorageItem item) async {
    await ref.read(downloadManagerProvider).delete(item.episode.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.deletedEpisode(item.episode.title))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final manager = ref.watch(downloadManagerProvider);
    final snapshot = manager.storageSnapshot;
    final l10n = context.l10n;
    _selection.retain(
      snapshot?.items.map((item) => item.episode.id) ?? const <int>[],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.downloadStorageTitle),
        actions: [
          IconButton(
            tooltip: l10n.refreshStorage,
            onPressed: manager.refreshStorageSnapshot,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: snapshot == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
              children: [
                _StorageSummary(snapshot: snapshot),
                if (snapshot.isLowStorage) ...[
                  const SizedBox(height: 12),
                  const _LowStorageWarning(),
                ],
                const SizedBox(height: 24),
                Text(
                  l10n.byPodcast,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (snapshot.podcasts.isEmpty)
                  Text(l10n.noDownloadsUsingStorage)
                else
                  ...snapshot.podcasts.map(
                    (podcast) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.podcasts_rounded),
                      title: Text(podcast.title),
                      subtitle: Text(l10n.episodeCount(podcast.episodeCount)),
                      trailing: Text(formatBytes(podcast.sizeBytes)),
                    ),
                  ),
                const Divider(height: 36),
                Text(
                  l10n.bulkCleanup,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: _podcastId,
                  decoration: InputDecoration(labelText: l10n.podcast),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(l10n.allPodcasts),
                    ),
                    ...snapshot.podcasts.map(
                      (podcast) => DropdownMenuItem(
                        value: podcast.podcastId,
                        child: Text(
                          podcast.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() => _podcastId = value),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<_PlayedFilter>(
                  initialValue: _played,
                  decoration: InputDecoration(labelText: l10n.playedState),
                  items: _PlayedFilter.values
                      .map(
                        (value) => DropdownMenuItem(
                          value: value,
                          child: Text(value.label(context)),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _played = value);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: _olderThanDays,
                  decoration: InputDecoration(labelText: l10n.downloadAge),
                  items: [
                    DropdownMenuItem(value: null, child: Text(l10n.anyAge)),
                    for (final days in const [7, 30, 90])
                      DropdownMenuItem(
                        value: days,
                        child: Text(l10n.olderThanDays(days)),
                      ),
                    DropdownMenuItem(
                      value: 365,
                      child: Text(l10n.olderThanOneYear),
                    ),
                  ],
                  onChanged: (value) => setState(() => _olderThanDays = value),
                ),
                const SizedBox(height: 16),
                Builder(
                  builder: (context) {
                    final matches = snapshot.items
                        .where(_filter().matches)
                        .length;
                    return FilledButton.icon(
                      onPressed: matches == 0 || _cleaning
                          ? null
                          : () => _cleanup(snapshot),
                      icon: _cleaning
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.delete_sweep_outlined),
                      label: Text(l10n.deleteMatchingDownloads(matches)),
                    );
                  },
                ),
                const Divider(height: 42),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.downloadedEpisodes,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (snapshot.items.isNotEmpty && !_selection.isActive)
                      IconButton(
                        tooltip: l10n.selectEpisodes,
                        onPressed: () => setState(_selection.begin),
                        icon: const Icon(Icons.checklist_rounded),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_selection.isActive) ...[
                  MultiSelectToolbar(
                    selectedCount: _selection.count,
                    totalCount: snapshot.items.length,
                    onClose: () => setState(_selection.clear),
                    onSelectRange: (range) => setState(
                      () => _selection.selectRange(
                        snapshot.items.map((item) => item.episode.id).toList(),
                        range,
                      ),
                    ),
                    actions: _downloadActions(snapshot.items),
                  ),
                  const SizedBox(height: 8),
                ],
                if (snapshot.items.isEmpty)
                  Text(l10n.downloadedEpisodesEmpty)
                else
                  ...snapshot.items.map(
                    (item) => ListTile(
                      selected: _selection.contains(item.episode.id),
                      selectedTileColor: Theme.of(
                        context,
                      ).colorScheme.secondaryContainer,
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.episode.title),
                      subtitle: Text(
                        '${item.episode.podcastTitle} · ${formatBytes(item.sizeBytes)} · ${DateFormat.yMMMd().format(item.downloadedAt.toLocal())}',
                      ),
                      onLongPress: () =>
                          setState(() => _selection.start(item.episode.id)),
                      onTap: _selection.isActive
                          ? () => setState(
                              () => _selection.toggle(item.episode.id),
                            )
                          : null,
                      trailing: _selection.isActive
                          ? Checkbox(
                              value: _selection.contains(item.episode.id),
                              onChanged: (_) => setState(
                                () => _selection.toggle(item.episode.id),
                              ),
                            )
                          : IconButton(
                              tooltip: l10n.deleteDownload,
                              onPressed: () => _deleteOne(item),
                              icon: const Icon(Icons.delete_outline_rounded),
                            ),
                    ),
                  ),
              ],
            ),
    );
  }

  List<MultiSelectAction> _downloadActions(List<DownloadStorageItem> items) {
    const actions = [
      EpisodeBulkAction.markPlayed,
      EpisodeBulkAction.markUnplayed,
      EpisodeBulkAction.deleteDownloads,
    ];
    return actions
        .map(
          (action) => MultiSelectAction(
            label: action.label(context),
            icon: action.icon,
            onSelected: () => _runBulkAction(items, action),
          ),
        )
        .toList(growable: false);
  }

  Future<void> _runBulkAction(
    List<DownloadStorageItem> items,
    EpisodeBulkAction action,
  ) async {
    final selected = _selection.selectedItems(items, (item) => item.episode.id);
    final result = await performEpisodeBulkAction(
      ref,
      selected.map((item) => item.episode),
      action,
    );
    await ref.read(downloadManagerProvider).refreshStorageSnapshot();
    if (!mounted) return;
    setState(_selection.clear);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(bulkActionMessage(context, action, result))),
    );
  }
}

class _StorageSummary extends StatelessWidget {
  const _StorageSummary({required this.snapshot});

  final DownloadStorageSnapshot snapshot;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          const Icon(Icons.storage_rounded, size: 34),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatBytes(snapshot.totalBytes),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  context.l10n.downloadedEpisodeCount(snapshot.items.length),
                ),
                if (snapshot.availableBytes != null)
                  Text(
                    context.l10n.freeOnDevice(
                      formatBytes(snapshot.availableBytes!),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _LowStorageWarning extends StatelessWidget {
  const _LowStorageWarning();

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: Theme.of(context).colorScheme.errorContainer,
    child: ListTile(
      leading: const Icon(Icons.warning_amber_rounded),
      title: Text(context.l10n.lowStorage),
      subtitle: Text(context.l10n.lowStorageReserveBody),
    ),
  );
}

enum _PlayedFilter {
  any(null),
  played(true),
  unplayed(false);

  const _PlayedFilter(this.value);

  final bool? value;

  String label(BuildContext context) => switch (this) {
    _PlayedFilter.any => context.l10n.playedOrUnplayed,
    _PlayedFilter.played => context.l10n.playedOnly,
    _PlayedFilter.unplayed => context.l10n.unplayedOnly,
  };
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 10 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}
