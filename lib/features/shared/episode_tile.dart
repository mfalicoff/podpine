import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/backend/podcast_backend.dart';
import '../../core/downloads/download_models.dart';
import '../../core/downloads/download_actions.dart';
import '../../core/l10n.dart';
import '../../providers.dart';
import '../details/podcast_detail_screen.dart';
import 'artwork.dart';
import '../../core/theme.dart';

class EpisodeTile extends ConsumerWidget {
  const EpisodeTile({
    super.key,
    required this.episode,
    this.compact = false,
    this.onLongPress,
    this.onRemoveFromInbox,
    this.selectionMode = false,
    this.selected = false,
    this.onSelected,
    this.number,
    this.leading,
    this.showPodcast = true,
  });
  final EpisodeRecord episode;
  final bool compact;
  final VoidCallback? onLongPress;
  final Future<void> Function()? onRemoveFromInbox;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onSelected;

  /// Position in an ordered list, shown in mono before the title.
  final int? number;

  /// Replaces [number], for example with a queue drag handle.
  final Widget? leading;

  /// Hide the podcast name on screens that already show it.
  final bool showPodcast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(downloadJobsProvider).valueOrNull ?? const [];
    final download = _jobFor(jobs, episode.id);
    final progress = episode.durationSeconds > 0
        ? (episode.positionSeconds / episode.durationSeconds).clamp(0.0, 1.0)
        : 0.0;
    final tokens = PodpineTokens.of(context);
    final theme = Theme.of(context);
    final downloaded =
        download?.downloadState == DownloadState.completed ||
        episode.downloaded;
    final meta = [
      if (showPodcast && episode.podcastTitle.trim().isNotEmpty)
        episode.podcastTitle.trim(),
      _metadata(context, episode),
      if (episode.completed) context.l10n.played,
      if (downloaded) context.l10n.downloaded,
    ].join(' — ').toUpperCase();
    final leadingSlot =
        leading ??
        (number == null
            ? null
            : Text(
                number!.toString().padLeft(2, '0'),
                style: tokens.mono(size: 13),
              ));
    return Semantics(
      button: true,
      label: episode.title,
      hint: episode.podcastTitle,
      selected: selectionMode ? selected : null,
      child: InkWell(
        onLongPress: onLongPress,
        onTap: selectionMode
            ? onSelected
            : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EpisodeDetailScreen(
                    episode: RemoteEpisode(
                      id: episode.id,
                      podcastId: episode.podcastId,
                      podcastTitle: episode.podcastTitle,
                      title: episode.title,
                      description: episode.description,
                      artworkUrl: episode.artworkUrl,
                      audioUrl: episode.audioUrl,
                      publishedAt: episode.publishedAt,
                      durationSeconds: episode.durationSeconds,
                      positionSeconds: episode.positionSeconds,
                      completed: episode.completed,
                      queued: episode.queued,
                      downloaded: episode.downloaded,
                      isYoutube: episode.isYoutube,
                      chaptersJson: episode.chaptersJson,
                    ),
                    localEpisode: episode,
                  ),
                ),
              ),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: EdgeInsets.symmetric(vertical: compact ? 12 : 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: tokens.rule)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selectionMode) ...[
                Checkbox(value: selected, onChanged: (_) => onSelected?.call()),
                const SizedBox(width: 4),
              ],
              if (leadingSlot != null)
                SizedBox(
                  width: 36,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: leadingSlot,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        height: 1.1,
                        color: episode.completed ? tokens.dim : tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(meta, style: tokens.mono()),
                    if (progress > 0 && !episode.completed) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: 96,
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                        ),
                      ),
                    ],
                    if (download != null &&
                        download.downloadState != DownloadState.completed) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: download.progress,
                        minHeight: 3,
                        color: tokens.signal,
                      ),
                      if (download.error != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          download.error!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.mono(size: 10, color: tokens.danger),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              if (PodpineTheme.roomForCovers(context)) ...[
                const SizedBox(width: 12),
                Artwork(
                  id: episode.podcastId,
                  title: episode.podcastTitle,
                  url: episode.artworkUrl,
                  size: compact ? 40 : 44,
                ),
              ],
              if (!selectionMode)
                SizedBox(
                  width: 36,
                  child: PopupMenuButton<String>(
                    tooltip: context.l10n.episodeActions,
                    padding: EdgeInsets.zero,
                    onSelected: (value) => _handleAction(context, ref, value),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'complete',
                        child: Text(
                          episode.completed
                              ? context.l10n.markUnplayed
                              : context.l10n.markPlayed,
                        ),
                      ),
                      PopupMenuItem(
                        value: 'queue',
                        child: Text(
                          episode.queued
                              ? context.l10n.removeFromQueue
                              : context.l10n.addToQueue,
                        ),
                      ),
                      if (!episode.queued)
                        PopupMenuItem(
                          value: 'next',
                          child: Text(context.l10n.playNext),
                        ),
                      ..._downloadMenuItems(context, download),
                      if (onRemoveFromInbox != null) ...[
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'remove-inbox',
                          child: Text(context.l10n.removeFromInboxKeepUnplayed),
                        ),
                      ],
                    ],
                    icon: const Icon(Icons.more_vert_rounded, size: 20),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    String value,
  ) async {
    final app = ref.read(appControllerProvider);
    try {
      switch (value) {
        case 'complete':
          await app.setCompleted(episode, !episode.completed);
        case 'queue':
          episode.queued
              ? await app.removeFromQueue(episode)
              : await app.addToQueue(episode);
        case 'next':
          await app.addToQueue(episode, next: true);
        case 'download':
          await startDownloadWithCellularConfirmation(context, ref, episode);
        case 'pause-download':
          await ref.read(downloadManagerProvider).pause(episode.id);
        case 'resume-download':
          await startDownloadWithCellularConfirmation(context, ref, episode);
        case 'retry-download':
          await startDownloadWithCellularConfirmation(context, ref, episode);
        case 'cancel-download':
          await ref.read(downloadManagerProvider).cancel(episode.id);
        case 'delete-download':
          await ref.read(downloadManagerProvider).delete(episode.id);
        case 'remove-inbox':
          await onRemoveFromInbox?.call();
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  static DownloadJobRecord? _jobFor(
    List<DownloadJobRecord> jobs,
    int episodeId,
  ) {
    for (final job in jobs) {
      if (job.episodeId == episodeId) return job;
    }
    return null;
  }

  static List<PopupMenuEntry<String>> _downloadMenuItems(
    BuildContext context,
    DownloadJobRecord? job,
  ) {
    final state = job?.downloadState;
    return switch (state) {
      null || DownloadState.dismissed => [
        PopupMenuItem(value: 'download', child: Text(context.l10n.download)),
      ],
      DownloadState.queued || DownloadState.downloading => [
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'pause-download',
          child: Text(context.l10n.pauseDownload),
        ),
        PopupMenuItem(
          value: 'cancel-download',
          child: Text(context.l10n.cancelDownload),
        ),
      ],
      DownloadState.paused => [
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'resume-download',
          child: Text(context.l10n.resumeDownload),
        ),
        PopupMenuItem(
          value: 'cancel-download',
          child: Text(context.l10n.cancelDownload),
        ),
      ],
      DownloadState.failed => [
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'retry-download',
          child: Text(context.l10n.retryDownload),
        ),
        PopupMenuItem(
          value: 'cancel-download',
          child: Text(context.l10n.cancelDownload),
        ),
      ],
      DownloadState.completed => [
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'delete-download',
          child: Text(context.l10n.deleteDownload),
        ),
      ],
    };
  }

  static String _metadata(BuildContext context, EpisodeRecord episode) {
    final published = DateFormat.MMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(episode.publishedAt.toLocal());
    final minutes = (episode.durationSeconds / 60).round();
    return minutes > 0
        ? '$published — ${context.l10n.lengthShort(minutes)}'
        : published;
  }
}
