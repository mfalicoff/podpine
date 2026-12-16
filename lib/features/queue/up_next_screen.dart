import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../providers.dart';
import '../home/home_screen.dart';
import '../shared/artwork.dart';
import 'queue_screen.dart';

/// The first section: what is playing, then the queue in order.
class UpNextScreen extends ConsumerWidget {
  const UpNextScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () => ref.read(appControllerProvider).refreshFromUser(),
    child: const QueueScreen(
      showTitle: false,
      header: _NowPlaying(),
      footer: _AllEpisodesLink(),
    ),
  );
}

class _NowPlaying extends ConsumerWidget {
  const _NowPlaying();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerControllerProvider);
    final episodes = ref.watch(episodesProvider).valueOrNull ?? const [];
    final playing = player.current;
    final EpisodeRecord? episode =
        playing ??
        episodes
            .where((e) => !e.completed && e.positionSeconds > 0)
            .firstOrNull;
    if (episode == null) return const SizedBox(height: 4);

    final tokens = PodpineTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final isCurrent = playing?.id == episode.id;
    final position = isCurrent
        ? player.position.inSeconds
        : episode.positionSeconds;
    // The player's length for the media playing; feeds often round or
    // omit it, which left the bar short of the end or empty.
    final total = isCurrent && player.duration > Duration.zero
        ? player.duration.inSeconds
        : episode.durationSeconds;
    final progress = total == 0 ? 0.0 : (position / total).clamp(0.0, 1.0);
    final remaining = ((total - position) / 60).ceil();
    final active = isCurrent && player.isPlaying;
    final covers = PodpineTheme.roomForCovers(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (isCurrent
                    ? context.l10n.nowPlaying
                    : context.l10n.continueListening)
                .toUpperCase(),
            style: tokens.mono(
              size: 12,
              weight: FontWeight.w600,
              color: active ? tokens.signalText : tokens.ink,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: covers
                          ? textTheme.headlineLarge
                          : textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      [
                        episode.podcastTitle,
                        if (total > 0 && remaining > 0)
                          context.l10n.lengthShort(remaining),
                      ].join(' — ').toUpperCase(),
                      style: tokens.mono(),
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
          const SizedBox(height: 16),
          Row(
            children: [
              Semantics(
                button: true,
                label: active ? context.l10n.pause : context.l10n.play,
                excludeSemantics: true,
                child: Material(
                  color: tokens.signal,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => isCurrent
                        ? player.toggle()
                        : player.playEpisode(episode),
                    child: SizedBox.square(
                      dimension: 52,
                      child: Icon(
                        active ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        size: 30,
                        color: tokens.onSignal,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  color: tokens.signal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _AllEpisodesLink extends StatelessWidget {
  const _AllEpisodesLink();

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 24),
        child: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                appBar: AppBar(title: Text(context.l10n.allEpisodes)),
                body: const HomeScreen(),
              ),
            ),
          ),
          child: Text(
            '${context.l10n.allEpisodes.toUpperCase()} →',
            style: tokens.mono(
              size: 12,
              weight: FontWeight.w600,
              color: tokens.ink,
            ),
          ),
        ),
      ),
    );
  }
}
