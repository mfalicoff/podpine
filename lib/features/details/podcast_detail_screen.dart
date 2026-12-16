import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_controller.dart';
import '../../core/backend/podcast_backend.dart';
import '../../core/database/app_database.dart';
import '../../core/downloads/download_models.dart';
import '../../core/downloads/download_actions.dart';
import '../../core/metadata_sanitizer.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../providers.dart';
import '../player/playback_options.dart';
import '../shared/artwork.dart';
import '../shared/multi_select.dart';
import '../shared/linkified_text.dart';
import '../downloads/download_settings_screen.dart';

class PodcastDetailScreen extends ConsumerStatefulWidget {
  const PodcastDetailScreen({super.key, required this.podcast});

  final RemotePodcast podcast;

  @override
  ConsumerState<PodcastDetailScreen> createState() =>
      _PodcastDetailScreenState();
}

class _PodcastDetailScreenState extends ConsumerState<PodcastDetailScreen> {
  PodcastDetailBundle? _bundle;
  bool _refreshing = false;
  bool _changingSubscription = false;
  String? _error;
  PodcastEpisodeFilter _filter = PodcastEpisodeFilter.all;
  final _selection = MultiSelectionController();

  @override
  void initState() {
    super.initState();
    _load();
    _loadFilter();
  }

  Future<void> _loadFilter() async {
    final id = widget.podcast.id;
    if (id == 0) return;
    final stored = await ref
        .read(appPreferencesProvider)
        .podcastEpisodeFilter(id);
    if (!mounted || stored == null) return;
    setState(() => _filter = PodcastEpisodeFilter.parse(stored));
  }

  void _setFilter(PodcastEpisodeFilter filter) {
    setState(() => _filter = filter);
    final id = (_bundle?.podcast ?? widget.podcast).id;
    if (id != 0) {
      ref.read(appPreferencesProvider).setPodcastEpisodeFilter(id, filter.name);
    }
  }

  Future<void> _load() async {
    final app = ref.read(appControllerProvider);
    final cached = await app.cachedPodcastDetails(widget.podcast);
    if (!mounted) return;
    setState(() => _bundle = cached);
    await _refresh();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final refreshed = await ref
          .read(appControllerProvider)
          .refreshPodcastDetails(_bundle?.podcast ?? widget.podcast);
      if (mounted) setState(() => _bundle = refreshed);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = _bundle == null || _bundle!.episodes.isEmpty
              ? context.l10n.podcastOffline
              : context.l10n.savedOffline;
        });
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _toggleSubscription() async {
    final bundle = _bundle;
    if (bundle == null || _changingSubscription) return;
    if (bundle.subscribed) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.unsubscribeQuestion),
          content: Text(
            context.l10n.unsubscribeBody(
              MetadataSanitizer.plainText(bundle.podcast.title),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.unsubscribe),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    setState(() => _changingSubscription = true);
    try {
      final app = ref.read(appControllerProvider);
      bundle.subscribed
          ? await app.unsubscribe(bundle.podcast)
          : await app.subscribe(bundle.podcast);
      final updated = await app.cachedPodcastDetails(bundle.podcast);
      if (mounted) setState(() => _bundle = updated);
      // Newly subscribed: swap the feed's preview episodes (temporary ids,
      // not playable from the library) for the server's own.
      if (!bundle.subscribed && mounted) await _refresh();
    } catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.toString())));
      }
    } finally {
      if (mounted) setState(() => _changingSubscription = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bundle = _bundle;
    final podcast = bundle?.podcast ?? widget.podcast;
    // The bundle is a snapshot; played, queued and progress changes made
    // anywhere else arrive through the database.
    final live = <int, EpisodeRecord>{
      for (final episode
          in ref.watch(episodesProvider).valueOrNull ?? const <EpisodeRecord>[])
        if (episode.podcastId == podcast.id) episode.id: episode,
    };
    EpisodeRecord? localFor(int id) => live[id] ?? bundle?.localEpisodes[id];
    final visibleEpisodes =
        bundle?.episodes
            .where((episode) => _filter.matches(episode, localFor(episode.id)))
            .toList(growable: false) ??
        const <RemoteEpisode>[];
    // Selection, and Select all, cover the episodes the filter shows.
    final localEpisodes = visibleEpisodes
        .map((episode) => localFor(episode.id))
        .whereType<EpisodeRecord>()
        .toList(growable: false);
    _selection.retain(localEpisodes.map((episode) => episode.id));
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: context.l10n.podcastDownloadSettings,
            onPressed: podcast.id == 0
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DownloadSettingsScreen(
                        podcastId: podcast.id,
                        podcastTitle: podcast.title,
                      ),
                    ),
                  ),
            icon: const Icon(Icons.download_for_offline_outlined),
          ),
          IconButton(
            tooltip: context.l10n.refreshDetails,
            onPressed: _refreshing ? null : _refresh,
            icon: _refreshing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: bundle == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  _pad(_PodcastHeader(podcast: podcast)),
                  const SizedBox(height: 18),
                  _pad(
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _subscribeButton(bundle.subscribed),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _pad(_Notice(message: _error!)),
                  ],
                  if (MetadataSanitizer.plainText(
                    podcast.description,
                  ).isNotEmpty) ...[
                    SectionHeading(context.l10n.about),
                    const SizedBox(height: 10),
                    _pad(
                      LinkifiedText(
                        MetadataSanitizer.plainText(podcast.description),
                      ),
                    ),
                  ],
                  if (podcast.categories.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _pad(
                      Text(
                        podcast.categories
                            .map(MetadataSanitizer.plainText)
                            .join(' / ')
                            .toUpperCase(),
                        style: PodpineTokens.of(context).mono(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  _pad(
                    _SafeLink(
                      label: context.l10n.website,
                      value: podcast.websiteUrl,
                    ),
                  ),
                  _pad(
                    _SafeLink(
                      label: context.l10n.feedUrl,
                      value: podcast.feedUrl,
                    ),
                  ),
                  SectionHeading(
                    [
                      context.l10n.episodes,
                      if (podcast.episodeCount > 0)
                        podcast.episodeCount.toString().padLeft(2, '0'),
                    ].join(' — '),
                    trailing: localEpisodes.isNotEmpty && !_selection.isActive
                        ? IconButton(
                            tooltip: context.l10n.selectEpisodes,
                            onPressed: () => setState(_selection.begin),
                            icon: const Icon(Icons.checklist_rounded),
                          )
                        : null,
                  ),
                  if (bundle.episodes.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                      child: Row(
                        children: [
                          for (final filter in PodcastEpisodeFilter.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(filter.label(context)),
                                selected: _filter == filter,
                                onSelected: (_) => _setFilter(filter),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (_selection.isActive) ...[
                    MultiSelectToolbar(
                      selectedCount: _selection.count,
                      totalCount: localEpisodes.length,
                      onClose: () => setState(_selection.clear),
                      onSelectRange: (range) => setState(
                        () => _selection.selectRange(
                          localEpisodes.map((episode) => episode.id).toList(),
                          range,
                        ),
                      ),
                      actions: _episodeActions(localEpisodes),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (bundle.episodes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: EmptyState(
                        icon: Icons.podcasts_outlined,
                        title: context.l10n.noEpisodesAvailable,
                        body: context.l10n.feedUpdating,
                      ),
                    )
                  else if (visibleEpisodes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: EmptyState(
                        icon: Icons.filter_alt_off_outlined,
                        title: context.l10n.noMatchingEpisodes,
                        body: context.l10n.chooseAnotherFilter,
                      ),
                    )
                  else
                    ...visibleEpisodes.map(
                      (episode) => _EpisodeCard(
                        episode: episode,
                        local: localFor(episode.id),
                        selectionMode:
                            _selection.isActive && localFor(episode.id) != null,
                        selected: _selection.contains(episode.id),
                        onLongPress: localFor(episode.id) == null
                            ? null
                            : () =>
                                  setState(() => _selection.start(episode.id)),
                        onSelected: localFor(episode.id) == null
                            ? null
                            : () =>
                                  setState(() => _selection.toggle(episode.id)),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  static Widget _pad(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );

  Widget _subscribeButton(bool subscribed) {
    final busy = _changingSubscription;
    final icon = busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(subscribed ? Icons.check_rounded : Icons.add_rounded);
    final label = Text(
      (subscribed ? context.l10n.subscribed : context.l10n.subscribe)
          .toUpperCase(),
    );
    final onPressed = busy ? null : _toggleSubscription;
    return subscribed
        ? OutlinedButton.icon(onPressed: onPressed, icon: icon, label: label)
        : FilledButton.icon(onPressed: onPressed, icon: icon, label: label);
  }

  List<MultiSelectAction> _episodeActions(List<EpisodeRecord> episodes) =>
      EpisodeBulkAction.values
          .where((action) => action != EpisodeBulkAction.removeFromInbox)
          .map(
            (action) => MultiSelectAction(
              label: action.label(context),
              icon: action.icon,
              onSelected: () => _runBulkAction(episodes, action),
            ),
          )
          .toList(growable: false);

  Future<void> _runBulkAction(
    List<EpisodeRecord> episodes,
    EpisodeBulkAction action,
  ) async {
    final selected = _selection.selectedItems(
      episodes,
      (episode) => episode.id,
    );
    final result = await performEpisodeBulkAction(ref, selected, action);
    final updated = await ref
        .read(appControllerProvider)
        .cachedPodcastDetails(_bundle?.podcast ?? widget.podcast);
    if (!mounted) return;
    setState(() {
      _bundle = updated;
      _selection.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(bulkActionMessage(context, action, result))),
    );
  }
}

class _PodcastHeader extends StatelessWidget {
  const _PodcastHeader({required this.podcast});
  final RemotePodcast podcast;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final tokens = PodpineTokens.of(context);
      final narrow = constraints.maxWidth < 520;
      final title = MetadataSanitizer.plainText(podcast.title);
      final author = MetadataSanitizer.plainText(podcast.author);
      final artwork = Artwork(
        id: podcast.id == 0 ? podcast.podcastIndexId : podcast.id,
        title: podcast.title,
        url: podcast.artworkUrl,
        size: narrow ? 168 : 200,
      );
      final details = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.isEmpty ? context.l10n.untitledPodcast : title,
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: 10),
          Text(
            [
              if (author.isNotEmpty) author,
              if (podcast.episodeCount > 0)
                context.l10n.episodeCount(podcast.episodeCount),
              if (podcast.explicit) context.l10n.explicit,
            ].join(' — ').toUpperCase(),
            style: tokens.mono(),
          ),
        ],
      );
      if (narrow) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [artwork, const SizedBox(height: 18), details],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          artwork,
          const SizedBox(width: 24),
          Expanded(child: details),
        ],
      );
    },
  );
}

class _SafeLink extends StatelessWidget {
  const _SafeLink({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final uri = MetadataSanitizer.safeHttpUri(value);
    if (uri == null) return const SizedBox.shrink();
    return Semantics(
      link: true,
      label: context.l10n.openLink(uri.toString()),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: const Icon(Icons.open_in_new_rounded),
        title: Text(label),
        subtitle: Text(
          uri.toString(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => launchUrl(uri, mode: LaunchMode.externalApplication),
      ),
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.episode,
    this.local,
    this.selectionMode = false,
    this.selected = false,
    this.onLongPress,
    this.onSelected,
  });
  final RemoteEpisode episode;
  final EpisodeRecord? local;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onLongPress;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final date = episode.publishedAt.year <= 1971
        ? null
        : DateFormat.yMMMd(
            Localizations.localeOf(context).toLanguageTag(),
          ).format(episode.publishedAt.toLocal());
    final minutes = (episode.durationSeconds / 60).round();
    final tokens = PodpineTokens.of(context);
    final played = local?.completed ?? episode.completed;
    final title = MetadataSanitizer.plainText(episode.title);
    return Semantics(
      button: true,
      selected: selectionMode ? selected : null,
      child: InkWell(
        onLongPress: onLongPress,
        onTap: selectionMode
            ? onSelected
            : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EpisodeDetailScreen(
                    episode: episode,
                    localEpisode: local,
                  ),
                ),
              ),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: selected ? tokens.wash : null,
            border: Border(bottom: BorderSide(color: tokens.rule)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selectionMode) ...[
                Checkbox(value: selected, onChanged: (_) => onSelected?.call()),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? context.l10n.untitledEpisode : title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: played ? tokens.dim : tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [
                        ?date,
                        if (minutes > 0) context.l10n.lengthShort(minutes),
                        if (played) context.l10n.played,
                        if (local?.downloaded ?? episode.downloaded)
                          context.l10n.downloaded,
                      ].join(' — ').toUpperCase(),
                      style: tokens.mono(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EpisodeDetailScreen extends ConsumerWidget {
  const EpisodeDetailScreen({
    super.key,
    required this.episode,
    this.localEpisode,
  });

  final RemoteEpisode episode;
  final EpisodeRecord? localEpisode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Follow the stored row, so Resume, chapters and progress stay current.
    final local =
        ref
            .watch(episodesProvider)
            .valueOrNull
            ?.where((stored) => stored.id == episode.id)
            .firstOrNull ??
        localEpisode;
    final jobs = ref.watch(downloadJobsProvider).valueOrNull ?? const [];
    DownloadJobRecord? download;
    for (final job in jobs) {
      if (job.episodeId == episode.id) {
        download = job;
        break;
      }
    }
    final chapters = ChapterParser.parse(
      local?.chaptersJson ?? episode.chaptersJson,
      description: episode.description,
    );
    final description = MetadataSanitizer.plainText(episode.description);
    final published = episode.publishedAt.year <= 1971
        ? context.l10n.publicationUnavailable
        : DateFormat.yMMMMd(
            Localizations.localeOf(context).toLanguageTag(),
          ).format(episode.publishedAt.toLocal());
    final duration = _duration(episode.durationSeconds);
    final tokens = PodpineTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final title = MetadataSanitizer.plainText(episode.title);
    final show = MetadataSanitizer.plainText(episode.podcastTitle);
    final played = local?.completed ?? episode.completed;
    final position = local?.positionSeconds ?? episode.positionSeconds;
    final status = [
      published,
      if (duration.isNotEmpty) duration,
      if (played)
        context.l10n.played
      else if (position > 0)
        context.l10n.inProgress,
      if (local?.queued ?? episode.queued) context.l10n.queued,
      if (local?.downloaded ?? episode.downloaded) context.l10n.downloaded,
    ].join(' — ').toUpperCase();
    final canPlay = local != null && local.audioUrl.isNotEmpty;
    final covers = PodpineTheme.roomForCovers(context);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (show.isNotEmpty) ...[
                            Text(
                              show.toUpperCase(),
                              style: tokens.mono(
                                size: 12,
                                weight: FontWeight.w600,
                                color: tokens.ink,
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          Text(
                            title.isEmpty
                                ? context.l10n.untitledEpisode
                                : title,
                            style: covers
                                ? textTheme.headlineLarge
                                : textTheme.headlineSmall,
                          ),
                        ],
                      ),
                    ),
                    if (covers) ...[
                      const SizedBox(width: 14),
                      Artwork(
                        id: episode.podcastId,
                        title: episode.podcastTitle,
                        url: episode.artworkUrl,
                        size: 84,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(status, style: tokens.mono()),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (canPlay)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: tokens.signal,
                          foregroundColor: tokens.onSignal,
                        ),
                        onPressed: () => ref
                            .read(playerControllerProvider)
                            .playEpisode(local),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          (local.positionSeconds > 0
                                  ? context.l10n.resume
                                  : context.l10n.play)
                              .toUpperCase(),
                        ),
                      ),
                    if (local != null)
                      _DownloadControls(episode: local, job: download),
                  ],
                ),
              ],
            ),
          ),
          if (description.isNotEmpty) ...[
            SectionHeading(context.l10n.showNotes),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: LinkifiedText(description),
            ),
          ],
          if (chapters.isNotEmpty) ...[
            SectionHeading(context.l10n.chapters(chapters.length)),
            ...chapters.map(
              (chapter) => InkWell(
                onTap: local == null
                    ? null
                    : () async {
                        await ref
                            .read(playerControllerProvider)
                            .playEpisode(local);
                        await ref
                            .read(playerControllerProvider)
                            .seek(chapter.start);
                      },
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: tokens.rule)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 72,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            _duration(chapter.start.inSeconds).isEmpty
                                ? '0:00'
                                : _duration(chapter.start.inSeconds),
                            style: tokens.mono(size: 12),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          chapter.title,
                          style: textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _duration(int seconds) {
    if (seconds <= 0) return '';
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final remaining = duration.inSeconds.remainder(60);
    return hours > 0
        ? '$hours:${minutes.toString().padLeft(2, '0')}:${remaining.toString().padLeft(2, '0')}'
        : '$minutes:${remaining.toString().padLeft(2, '0')}';
  }
}

class _DownloadControls extends ConsumerWidget {
  const _DownloadControls({required this.episode, required this.job});

  final EpisodeRecord episode;
  final DownloadJobRecord? job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = job?.downloadState;
    final (icon, label, action) = switch (state) {
      null || DownloadState.dismissed => (
        Icons.download_rounded,
        context.l10n.download,
        () => startDownloadWithCellularConfirmation(context, ref, episode),
      ),
      DownloadState.queued || DownloadState.downloading => (
        Icons.pause_rounded,
        context.l10n.pauseDownload,
        () => ref.read(downloadManagerProvider).pause(episode.id),
      ),
      DownloadState.paused => (
        Icons.download_rounded,
        context.l10n.resumeDownload,
        () => startDownloadWithCellularConfirmation(context, ref, episode),
      ),
      DownloadState.failed => (
        Icons.refresh_rounded,
        context.l10n.retryDownload,
        () => startDownloadWithCellularConfirmation(context, ref, episode),
      ),
      DownloadState.completed => (
        Icons.delete_outline_rounded,
        context.l10n.deleteDownload,
        () => ref.read(downloadManagerProvider).delete(episode.id),
      ),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await action();
            } catch (error) {
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(error.toString())));
              }
            }
          },
          icon: Icon(icon),
          label: Text(label.toUpperCase()),
        ),
        if (job != null && state != DownloadState.completed) ...[
          const SizedBox(height: 7),
          SizedBox(
            width: 160,
            child: LinearProgressIndicator(value: job!.progress),
          ),
          if (job!.error != null) ...[
            const SizedBox(height: 6),
            Text(
              job!.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            onPressed: () =>
                ref.read(downloadManagerProvider).cancel(episode.id),
            child: Text(context.l10n.cancel.toUpperCase()),
          ),
        ],
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Row(
      children: [
        const Icon(Icons.cloud_off_outlined, size: 19),
        const SizedBox(width: 9),
        Expanded(child: Text(message)),
      ],
    ),
  );
}

/// Episode filters on a podcast's page, remembered per podcast.
enum PodcastEpisodeFilter {
  all,
  unplayed,
  inProgress,
  played,
  downloaded;

  static PodcastEpisodeFilter parse(String? value) => values.firstWhere(
    (filter) => filter.name == value,
    orElse: () => PodcastEpisodeFilter.all,
  );

  String label(BuildContext context) => switch (this) {
    all => context.l10n.filterAll,
    unplayed => context.l10n.filterUnplayed,
    inProgress => context.l10n.inProgress,
    played => context.l10n.filterPlayed,
    downloaded => context.l10n.filterDownloaded,
  };

  /// Local state, when cached, is fresher than the server's copy.
  bool matches(RemoteEpisode episode, EpisodeRecord? local) {
    final completed = local?.completed ?? episode.completed;
    final position = local?.positionSeconds ?? episode.positionSeconds;
    return switch (this) {
      all => true,
      unplayed => !completed,
      inProgress => !completed && position > 0,
      played => completed,
      downloaded => local?.downloaded ?? episode.downloaded,
    };
  }
}
