import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend/podcast_backend.dart';
import '../../core/database/app_database.dart';
import '../../core/l10n.dart';
import '../../core/metadata_sanitizer.dart';
import '../../core/theme.dart';
import '../../providers.dart';
import '../shared/artwork.dart';
import '../shared/episode_tile.dart';

/// The Playlists section: the server's smart playlists, newest rules first.
class PlaylistsScreen extends ConsumerStatefulWidget {
  const PlaylistsScreen({super.key});

  @override
  ConsumerState<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends ConsumerState<PlaylistsScreen> {
  late Future<List<RemotePlaylist>> _playlists;

  @override
  void initState() {
    super.initState();
    _playlists = _load();
  }

  Future<List<RemotePlaylist>> _load() =>
      ref.read(appControllerProvider).playlists();

  Future<void> _reload() async {
    final next = _load();
    setState(() {
      _playlists = next;
    });
    await next.catchError((_) => const <RemotePlaylist>[]);
  }

  @override
  Widget build(BuildContext context) {
    // Reload after each sync and when the connection changes.
    ref.listen(
      appControllerProvider.select(
        (app) => (app.lastSyncedAt, app.demoMode, app.userId),
      ),
      (_, _) => _reload(),
    );
    final supported = ref.watch(
      appControllerProvider.select((app) => app.supportsPlaylists),
    );
    final l10n = context.l10n;
    return RefreshIndicator(
      onRefresh: _reload,
      child: FutureBuilder<List<RemotePlaylist>>(
        future: _playlists,
        builder: (context, snapshot) {
          final playlists = snapshot.data;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: SectionHeading(
                  playlists == null
                      ? l10n.playlists
                      : l10n.playlistCount(playlists.length),
                ),
              ),
              if (!supported)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.playlist_play_rounded,
                    title: l10n.playlistsUnsupported,
                    body: l10n.playlistsUnsupportedBody,
                  ),
                )
              else if (snapshot.hasError)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: l10n.playlistsUnavailable,
                    body: l10n.pullToRetry,
                  ),
                )
              else if (playlists == null)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (playlists.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.playlist_add_rounded,
                    title: l10n.noPlaylists,
                    body: l10n.noPlaylistsBody,
                  ),
                )
              else
                SliverList.builder(
                  itemCount: playlists.length,
                  itemBuilder: (context, index) =>
                      _PlaylistRow(playlist: playlists[index]),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          );
        },
      ),
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({required this.playlist});

  final RemotePlaylist playlist;

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    final description = MetadataSanitizer.plainText(playlist.description);
    final meta = [
      if (playlist.episodeCount case final count?)
        context.l10n.episodeCount(count),
      if (playlist.isSystem) context.l10n.systemPlaylist,
    ].join(' — ').toUpperCase();
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlaylistScreen(playlist: playlist),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: tokens.rule)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _name(context, playlist),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: tokens.graphite),
                    ),
                  ],
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(meta, style: tokens.mono()),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: tokens.graphite),
          ],
        ),
      ),
    );
  }
}

String _name(BuildContext context, RemotePlaylist playlist) {
  final name = MetadataSanitizer.plainText(playlist.name);
  return name.isEmpty ? context.l10n.playlists : name;
}

/// One playlist: its rules' current episodes, numbered in the server's order.
class PlaylistScreen extends ConsumerStatefulWidget {
  const PlaylistScreen({super.key, required this.playlist});

  final RemotePlaylist playlist;

  @override
  ConsumerState<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends ConsumerState<PlaylistScreen> {
  late Future<List<int>> _ids;

  @override
  void initState() {
    super.initState();
    _ids = _load();
  }

  Future<List<int>> _load() =>
      ref.read(appControllerProvider).playlistEpisodeIds(widget.playlist);

  Future<void> _reload() async {
    final next = _load();
    setState(() => _ids = next);
    await next.catchError((_) => const <int>[]);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    final l10n = context.l10n;
    final description = MetadataSanitizer.plainText(
      widget.playlist.description,
    );
    return Scaffold(
      appBar: AppBar(),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<List<int>>(
          future: _ids,
          builder: (context, ids) => StreamBuilder<List<EpisodeRecord>>(
            stream: ids.hasData
                ? ref.read(databaseProvider).watchEpisodesByIds(ids.data!)
                : null,
            builder: (context, snapshot) {
              final episodes = snapshot.data;
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name(context, widget.playlist),
                            style: Theme.of(context).textTheme.displaySmall,
                          ),
                          if (description.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              description,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(color: tokens.graphite),
                            ),
                          ],
                          if (episodes != null && episodes.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _Actions(episodes: episodes),
                          ],
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SectionHeading(
                      episodes == null
                          ? l10n.episodes
                          : '${l10n.episodes} — '
                                '${episodes.length.toString().padLeft(2, '0')}',
                    ),
                  ),
                  if (ids.hasError)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(
                        icon: Icons.cloud_off_outlined,
                        title: l10n.playlistsUnavailable,
                        body: l10n.pullToRetry,
                      ),
                    )
                  else if (episodes == null)
                    const SliverFillRemaining(
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (episodes.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(
                        icon: Icons.playlist_remove_rounded,
                        title: l10n.playlistEmpty,
                        body: l10n.playlistEmptyBody,
                      ),
                    )
                  else
                    SliverList.builder(
                      itemCount: episodes.length,
                      itemBuilder: (context, index) => EpisodeTile(
                        episode: episodes[index],
                        number: index + 1,
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Play starts the first episode; Queue all appends the rest to Up next
/// without disturbing what is already queued.
class _Actions extends ConsumerWidget {
  const _Actions({required this.episodes});

  final List<EpisodeRecord> episodes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = PodpineTokens.of(context);
    final l10n = context.l10n;
    final playable = episodes.where((episode) => episode.audioUrl.isNotEmpty);
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        if (playable.isNotEmpty)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: tokens.signal,
              foregroundColor: tokens.onSignal,
            ),
            onPressed: () =>
                ref.read(playerControllerProvider).playEpisode(playable.first),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(l10n.play.toUpperCase()),
          ),
        OutlinedButton.icon(
          onPressed: () => _queueAll(context, ref),
          icon: const Icon(Icons.playlist_add_rounded),
          label: Text(l10n.queueAll.toUpperCase()),
        ),
      ],
    );
  }

  Future<void> _queueAll(BuildContext context, WidgetRef ref) async {
    final app = ref.read(appControllerProvider);
    var added = 0;
    for (final episode in episodes.where((episode) => !episode.queued)) {
      await app.addToQueue(episode);
      added++;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.queuedCount(added))));
  }
}
