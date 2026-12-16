import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/semantics.dart';

import '../../core/metadata_sanitizer.dart';
import '../../core/l10n.dart';
import '../../providers.dart';
import '../shared/artwork.dart';
import '../shared/linkified_text.dart';
import 'playback_options.dart';
import 'player_controller.dart';
import '../../core/theme.dart';

class PlayerBar extends ConsumerWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerControllerProvider);
    final episode = player.current;
    if (episode == null) return const SizedBox.shrink();
    final tokens = PodpineTokens.of(context);
    final progress = player.duration.inMilliseconds == 0
        ? 0.0
        : player.position.inMilliseconds / player.duration.inMilliseconds;
    return Semantics(
      container: true,
      button: true,
      explicitChildNodes: true,
      label: context.l10n.openPlayer(episode.title),
      child: Material(
        color: tokens.panel,
        child: InkWell(
          // The root navigator: the full player covers the bottom bar too.
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MediaQuery.of(context).disableAnimations
                ? PageRouteBuilder<void>(
                    fullscreenDialog: true,
                    transitionDuration: Duration.zero,
                    reverseTransitionDuration: Duration.zero,
                    pageBuilder: (_, _, _) => const _FullPlayerPage(),
                  )
                : MaterialPageRoute<void>(
                    fullscreenDialog: true,
                    builder: (_) => const _FullPlayerPage(),
                  ),
          ),
          child: Column(
            children: [
              if (player.error != null) _PlaybackError(player: player),
              LinearProgressIndicator(
                value: progress.clamp(0, 1),
                minHeight: 2,
                color: tokens.signal,
                backgroundColor: tokens.panelRaised,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Artwork(
                      id: episode.podcastId,
                      title: episode.podcastTitle,
                      url: episode.artworkUrl,
                      size: 44,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            episode.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(color: tokens.onPanel),
                          ),
                          Text(
                            episode.podcastTitle.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.mono(color: tokens.onPanelMuted),
                          ),
                        ],
                      ),
                    ),
                    _OrderedPlaybackControl(
                      order: 1,
                      label: context.l10n.skipBack,
                      child: IconButton(
                        color: tokens.onPanel,
                        tooltip: context.l10n.skipBack,
                        onPressed: () => player.skip(-skipBackSeconds),
                        icon: const SkipIcon(seconds: skipBackSeconds),
                      ),
                    ),
                    _OrderedPlaybackControl(
                      order: 2,
                      label: player.isPlaying
                          ? context.l10n.pause
                          : context.l10n.play,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: tokens.signal,
                          foregroundColor: tokens.onSignal,
                        ),
                        tooltip: player.isPlaying
                            ? context.l10n.pause
                            : context.l10n.play,
                        onPressed: player.loading ? null : player.toggle,
                        icon: player.loading
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: tokens.onSignal,
                                ),
                              )
                            : Icon(
                                player.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                      ),
                    ),
                    _OrderedPlaybackControl(
                      order: 3,
                      label: context.l10n.skipForward,
                      child: IconButton(
                        color: tokens.onPanel,
                        tooltip: context.l10n.skipForward,
                        onPressed: () => player.skip(skipForwardSeconds),
                        icon: const SkipIcon(
                          seconds: skipForwardSeconds,
                          forward: true,
                        ),
                      ),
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

class _OrderedPlaybackControl extends StatelessWidget {
  const _OrderedPlaybackControl({
    required this.order,
    required this.label,
    required this.child,
  });

  final double order;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    sortKey: OrdinalSortKey(order),
    label: label,
    button: true,
    excludeSemantics: true,
    child: FocusTraversalOrder(order: NumericFocusOrder(order), child: child),
  );
}

class _PlaybackError extends StatelessWidget {
  const _PlaybackError({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: Theme.of(context).colorScheme.errorContainer,
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: Row(
      children: [
        Icon(
          Icons.error_outline_rounded,
          color: Theme.of(context).colorScheme.onErrorContainer,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            player.error!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onErrorContainer,
              fontSize: 12,
            ),
          ),
        ),
        if (player.errorCanRetry)
          TextButton(onPressed: player.retry, child: Text(context.l10n.retry)),
        IconButton(
          tooltip: context.l10n.dismissPlaybackError,
          onPressed: player.dismissError,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );
}

/// The full player, opened from the mini player as its own screen.
class _FullPlayerPage extends ConsumerWidget {
  const _FullPlayerPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Close the page if playback ends and nothing is current any more.
    final hasEpisode = ref.watch(
      playerControllerProvider.select((player) => player.current != null),
    );
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
        ),
      ),
      body: hasEpisode ? const _FullPlayer() : const SizedBox.shrink(),
    );
  }
}

class _FullPlayer extends ConsumerWidget {
  const _FullPlayer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerControllerProvider);
    final episode = player.current;
    if (episode == null) return const SizedBox.shrink();
    final max = player.duration.inMilliseconds
        .toDouble()
        .clamp(1, double.infinity)
        .toDouble();
    final showNotes = MetadataSanitizer.plainText(episode.description);
    final tokens = PodpineTokens.of(context);
    final speed =
        '${player.speed.toStringAsFixed(player.speed % 1 == 0 ? 1 : 2)}×'
        '${player.hasPodcastSpeedOverride ? ' (${context.l10n.podcast})' : ''}';
    final silence =
        '${context.l10n.silence} ${player.skipSilence.label}'
        '${player.hasPodcastSkipSilenceOverride ? ' (${context.l10n.podcast})' : ''}';
    final sleep = player.sleepAtEpisodeEnd
        ? context.l10n.endOfEpisode
        : switch (player.sleepTimerRemaining) {
            final remaining? => context.l10n.lengthShort(
              remaining.inMinutes + 1,
            ),
            null => null,
          };
    final covers = PodpineTheme.roomForCovers(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              episode.podcastTitle.toUpperCase(),
              style: tokens.mono(
                size: 12,
                weight: FontWeight.w600,
                color: player.isPlaying ? tokens.signalText : tokens.ink,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    episode.title,
                    style: covers
                        ? Theme.of(context).textTheme.headlineLarge
                        : Theme.of(context).textTheme.headlineSmall,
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
            const SizedBox(height: 8),
            if (player.currentChapter case final chapter?) ...[
              Text(chapter.title.toUpperCase(), style: tokens.mono()),
              const SizedBox(height: 6),
            ],
            Text(
              [speed, silence, ?sleep].join(' — ').toUpperCase(),
              style: tokens.mono(color: tokens.ink),
            ),
            const SizedBox(height: 20),
            _SeekBar(player: player, max: max),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: context.l10n.skipBack,
                  iconSize: 32,
                  onPressed: () => player.skip(-skipBackSeconds),
                  icon: const SkipIcon(seconds: skipBackSeconds),
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: PodpineTokens.of(context).signal,
                    foregroundColor: PodpineTokens.of(context).onSignal,
                  ),
                  tooltip: player.isPlaying
                      ? context.l10n.pause
                      : context.l10n.play,
                  iconSize: 40,
                  padding: const EdgeInsets.all(16),
                  onPressed: player.toggle,
                  icon: Icon(
                    player.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.skipForward,
                  iconSize: 32,
                  onPressed: () => player.skip(skipForwardSeconds),
                  icon: const SkipIcon(
                    seconds: skipForwardSeconds,
                    forward: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // One row of equal cells, icon over label, so all four fit at
            // any phone width; large text falls back to wrapping.
            if (PodpineTheme.roomForCovers(context))
              Row(
                children: [
                  for (final option in _options(context, player))
                    Expanded(child: option.stacked(context)),
                ],
              )
            else
              Wrap(
                spacing: 4,
                children: [
                  for (final option in _options(context, player))
                    option.inline(),
                ],
              ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(bottom: 2),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: tokens.ink, width: 2)),
              ),
              child: Semantics(
                header: true,
                child: Text(
                  context.l10n.showNotes.toUpperCase(),
                  style: tokens.mono(
                    size: 12,
                    weight: FontWeight.w600,
                    color: tokens.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (showNotes.isEmpty)
              Text(
                context.l10n.noShowNotes,
                style: TextStyle(color: tokens.graphite),
              )
            else
              LinkifiedText(showNotes),
          ],
        ),
      ),
    );
  }

  static String _time(Duration value) => clockTime(value);

  static List<_PlayerOption> _options(
    BuildContext context,
    PlayerController player,
  ) => [
    _PlayerOption(
      icon: Icons.speed_rounded,
      label: context.l10n.speed,
      onPressed: () => _showSpeed(context, player),
    ),
    _PlayerOption(
      icon: Icons.graphic_eq_rounded,
      label: context.l10n.silence,
      onPressed: () => _showSkipSilence(context, player),
    ),
    if (player.chapters.isNotEmpty)
      _PlayerOption(
        icon: Icons.list_rounded,
        label: context.l10n.chaptersButton,
        semanticsLabel: context.l10n.chapters(player.chapters.length),
        onPressed: () => _showChapters(context, player),
      ),
    _PlayerOption(
      icon: Icons.bedtime_outlined,
      label: context.l10n.timer,
      onPressed: () => _showSleepTimer(context, player),
    ),
  ];

  static Future<void> _showSpeed(
    BuildContext context,
    PlayerController player,
  ) {
    var selected = player.speed;
    var forPodcast = player.hasPodcastSpeedOverride;
    return showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(context.l10n.playbackSpeed),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${selected.toStringAsFixed(2)}×',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Slider(
                value: selected,
                min: 0.5,
                max: 3,
                divisions: 50,
                label: '${selected.toStringAsFixed(2)}×',
                onChanged: (value) => setState(() => selected = value),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: forPodcast,
                title: Text(
                  context.l10n.onlyForPodcast(
                    player.current?.podcastTitle ?? '',
                  ),
                ),
                subtitle: Text(context.l10n.globalDefaultExplanation),
                onChanged: (value) =>
                    setState(() => forPodcast = value ?? false),
              ),
            ],
          ),
          actions: [
            if (player.hasPodcastSpeedOverride)
              TextButton(
                onPressed: () async {
                  await player.clearPodcastSpeedOverride();
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(context.l10n.useGlobal),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () async {
                await player.setSpeed(selected, forPodcast: forPodcast);
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(context.l10n.apply),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _showSkipSilence(
    BuildContext context,
    PlayerController player,
  ) {
    var selected = player.skipSilence;
    var forPodcast = player.hasPodcastSkipSilenceOverride;
    return showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(context.l10n.skipSilence),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioGroup<SkipSilenceStrength>(
                groupValue: selected,
                onChanged: (value) =>
                    setState(() => selected = value ?? selected),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final strength in SkipSilenceStrength.values)
                      RadioListTile<SkipSilenceStrength>(
                        contentPadding: EdgeInsets.zero,
                        value: strength,
                        title: Text(strength.label),
                        subtitle: strength == SkipSilenceStrength.conservative
                            ? Text(context.l10n.recommendedNaturalSpeech)
                            : null,
                      ),
                  ],
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: forPodcast,
                title: Text(
                  context.l10n.onlyForPodcast(
                    player.current?.podcastTitle ?? '',
                  ),
                ),
                onChanged: (value) =>
                    setState(() => forPodcast = value ?? false),
              ),
              Text(
                player.skipSilenceDiagnostics,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            if (player.hasPodcastSkipSilenceOverride)
              TextButton(
                onPressed: () async {
                  await player.clearPodcastSkipSilenceOverride();
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(context.l10n.useGlobal),
              ),
            FilledButton(
              onPressed: () async {
                await player.setSkipSilence(selected, forPodcast: forPodcast);
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(context.l10n.apply),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _showSleepTimer(
    BuildContext context,
    PlayerController player,
  ) => showDialog<void>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(context.l10n.sleepTimer),
      children: [
        for (final minutes in <int>[10, 15, 30, 45, 60])
          SimpleDialogOption(
            onPressed: () async {
              await player.setSleepTimer(Duration(minutes: minutes));
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(context.l10n.minutes(minutes)),
          ),
        SimpleDialogOption(
          onPressed: () async {
            await player.setSleepTimer(null, endOfEpisode: true);
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(context.l10n.endOfEpisode),
        ),
        if (player.sleepTimerEndsAt != null || player.sleepAtEpisodeEnd)
          SimpleDialogOption(
            onPressed: () async {
              await player.setSleepTimer(null);
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(context.l10n.cancelTimer),
          ),
      ],
    ),
  );

  static Future<void> _showChapters(
    BuildContext context,
    PlayerController player,
  ) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    sheetAnimationStyle: MediaQuery.of(context).disableAnimations
        ? AnimationStyle.noAnimation
        : null,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
            child: Text(
              context.l10n.chapters(player.chapters.length),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          for (final chapter in player.chapters)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              selected: chapter.start == player.currentChapter?.start,
              selectedColor: PodpineTokens.of(context).signalText,
              leading: SizedBox(
                // Wide enough for "1:23:45", so every title lines up.
                width: 52 * MediaQuery.textScalerOf(context).scale(1),
                child: Text(
                  _time(chapter.start),
                  style: PodpineTokens.of(context).mono(
                    color: chapter.start == player.currentChapter?.start
                        ? PodpineTokens.of(context).signalText
                        : null,
                  ),
                ),
              ),
              title: Text(chapter.title),
              onTap: () async {
                await player.seek(chapter.start);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
    ),
  );
}

/// Matches the lock-screen intervals set in `PodpineAudioHandler`.
const skipBackSeconds = 15;
const skipForwardSeconds = 30;

/// Material ships only 5/10/30-second replay glyphs, so the interval is drawn
/// over the plain arrow to keep the icon truthful about what the button does.
class SkipIcon extends StatelessWidget {
  const SkipIcon({super.key, required this.seconds, this.forward = false});

  final int seconds;
  final bool forward;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final size = iconTheme.size ?? 24;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.flip(
              flipX: forward,
              child: const Icon(Icons.replay_rounded),
            ),
            Padding(
              padding: EdgeInsets.only(top: size * .14),
              child: Text(
                '$seconds',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: PodpineTheme.monoFamily,
                  fontSize: size * .3,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  color: iconTheme.color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "4:05", or "1:04:05" from an hour on.
String clockTime(Duration value) {
  final duration = value.isNegative ? Duration.zero : value;
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${minutes.toString().padLeft(2, '0')}:$seconds'
      : '$minutes:$seconds';
}

/// The scrubber. Dragging moves only the thumb and the times; the seek is
/// sent once, on release, so playback does not stutter or pull the thumb
/// back mid-drag. The thumb grows while held, to see and grab it.
class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.player, required this.max});

  final PlayerController player;
  final double max;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    final player = widget.player;
    final value = (_dragging ?? player.position.inMilliseconds.toDouble())
        .clamp(0, widget.max)
        .toDouble();
    final shown = Duration(milliseconds: value.round());
    final held = _dragging != null;
    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: held ? 6 : 4,
            thumbShape: RoundSliderThumbShape(
              enabledThumbRadius: held ? 14 : 9,
              pressedElevation: 2,
            ),
            overlayShape: RoundSliderOverlayShape(
              overlayRadius: held ? 30 : 22,
            ),
          ),
          child: Slider(
            value: value,
            max: widget.max,
            onChangeStart: (start) => setState(() => _dragging = start),
            onChanged: (next) => setState(() => _dragging = next),
            onChangeEnd: (end) async {
              await player.seek(Duration(milliseconds: end.round()));
              if (mounted) setState(() => _dragging = null);
            },
            activeColor: tokens.signal,
            thumbColor: tokens.signal,
            semanticFormatterCallback: (value) =>
                '${context.l10n.playbackPosition} '
                '${clockTime(Duration(milliseconds: value.round()))}',
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                clockTime(shown),
                style: tokens.mono(
                  size: held ? 14 : 12,
                  color: held ? tokens.signalText : null,
                ),
              ),
              Text(
                '-${clockTime(player.duration - shown)}',
                style: tokens.mono(size: held ? 14 : 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlayerOption {
  const _PlayerOption({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.semanticsLabel,
  });

  final IconData icon;
  final String label;
  final String? semanticsLabel;
  final VoidCallback onPressed;

  Widget _labelled(Widget child) => Semantics(
    label: semanticsLabel ?? label,
    button: true,
    excludeSemantics: true,
    child: child,
  );

  Widget stacked(BuildContext context) => _labelled(
    InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: PodpineTokens.of(context).ink),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textButtonTheme.style?.textStyle
                    ?.resolve(const <WidgetState>{}),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget inline() => _labelled(
    TextButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label)),
  );
}
