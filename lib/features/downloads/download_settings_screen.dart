import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/downloads/download_models.dart';
import '../../core/l10n.dart';
import '../../providers.dart';
import 'download_storage_screen.dart';

class DownloadSettingsScreen extends ConsumerStatefulWidget {
  const DownloadSettingsScreen({super.key, this.podcastId, this.podcastTitle});

  final int? podcastId;
  final String? podcastTitle;

  @override
  ConsumerState<DownloadSettingsScreen> createState() =>
      _DownloadSettingsScreenState();
}

class _DownloadSettingsScreenState
    extends ConsumerState<DownloadSettingsScreen> {
  DownloadRuleSettings? _settings;
  bool _usePodcastOverride = false;
  bool _saving = false;

  bool get _isPodcast => widget.podcastId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final database = ref.read(databaseProvider);
    final global =
        (await database.downloadPreferences())?.settings ??
        const DownloadRuleSettings();
    final podcastId = widget.podcastId;
    final override = podcastId == null
        ? null
        : await database.podcastDownloadOverride(podcastId);
    if (podcastId == null) {
      await ref.read(downloadManagerProvider).refreshStorageSnapshot();
    }
    if (!mounted) return;
    setState(() {
      _usePodcastOverride = override != null;
      _settings = override?.settings ?? global;
    });
  }

  Future<void> _save() async {
    final settings = _settings;
    if (settings == null || _saving) return;
    setState(() => _saving = true);
    try {
      final database = ref.read(databaseProvider);
      final podcastId = widget.podcastId;
      if (podcastId == null) {
        await database.setDownloadPreferences(settings.toGlobalCompanion());
      } else if (_usePodcastOverride) {
        await database.setPodcastDownloadOverride(
          settings.toPodcastCompanion(podcastId),
        );
      } else {
        await database.clearPodcastDownloadOverride(podcastId);
      }
      final manager = ref.read(downloadManagerProvider);
      await manager.evaluateRules();
      await manager.refreshStorageSnapshot();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _update(DownloadRuleSettings value) => setState(() => _settings = value);

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isPodcast ? l10n.podcastDownloads : l10n.automaticDownloads,
        ),
        actions: [
          TextButton(
            onPressed: settings == null || _saving ? null : _save,
            child: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.save),
          ),
        ],
      ),
      body: settings == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
              children: [
                if (_isPodcast) ...[
                  Text(
                    widget.podcastTitle ?? l10n.thisPodcast,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.useCustomRules),
                    subtitle: Text(l10n.useCustomRulesBody),
                    value: _usePodcastOverride,
                    onChanged: (value) =>
                        setState(() => _usePodcastOverride = value),
                  ),
                  const Divider(height: 30),
                ] else ...[
                  _StorageSettingsTile(
                    snapshot: ref
                        .watch(downloadManagerProvider)
                        .storageSnapshot,
                  ),
                  const Divider(height: 30),
                ],
                IgnorePointer(
                  ignoring: _isPodcast && !_usePodcastOverride,
                  child: Opacity(
                    opacity: _isPodcast && !_usePodcastOverride ? 0.5 : 1,
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.downloadNewAutomatically),
                          subtitle: Text(l10n.downloadNewAutomaticallyBody),
                          value: settings.automatic,
                          onChanged: (value) =>
                              _update(settings.copyWith(automatic: value)),
                        ),
                        if (!_isPodcast)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(l10n.downloadQueuedEpisodes),
                            subtitle: Text(l10n.downloadQueuedEpisodesBody),
                            value: settings.downloadQueued,
                            onChanged: (value) => _update(
                              settings.copyWith(downloadQueued: value),
                            ),
                          ),
                        _RuleDropdown<int>(
                          title: l10n.episodeLimit,
                          value: settings.episodeLimit,
                          values: const [1, 2, 3, 5, 10, 20],
                          label: (value) => '$value',
                          onChanged: (value) =>
                              _update(settings.copyWith(episodeLimit: value)),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.wifiOnly),
                          subtitle: Text(l10n.wifiOnlyBody),
                          value: settings.wifiOnly,
                          onChanged: (value) =>
                              _update(settings.copyWith(wifiOnly: value)),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.onlyWhileCharging),
                          value: settings.chargingOnly,
                          onChanged: (value) =>
                              _update(settings.copyWith(chargingOnly: value)),
                        ),
                        _RuleDropdown<int>(
                          title: l10n.keepFreeStorage,
                          value: settings.storageFloorBytes ~/ (1024 * 1024),
                          values: const [0, 100, 250, 500, 1024, 2048, 5120],
                          label: (value) => value >= 1024
                              ? l10n.sizeGigabytes(value ~/ 1024)
                              : l10n.sizeMegabytes(value),
                          onChanged: (value) => _update(
                            settings.copyWith(
                              storageFloorBytes: value * 1024 * 1024,
                            ),
                          ),
                        ),
                        _RuleDropdown<PlayedDownloadRetention>(
                          title: l10n.deletePlayedDownloads,
                          value: settings.retention,
                          values: PlayedDownloadRetention.values,
                          label: (value) => switch (value) {
                            PlayedDownloadRetention.never =>
                              l10n.retentionNever,
                            PlayedDownloadRetention.immediate =>
                              l10n.retentionImmediately,
                            PlayedDownloadRetention.delayed =>
                              l10n.retentionDelayed,
                          },
                          onChanged: (value) =>
                              _update(settings.copyWith(retention: value)),
                        ),
                        if (settings.retention ==
                            PlayedDownloadRetention.delayed)
                          _RuleDropdown<int>(
                            title: l10n.deletionDelay,
                            value: settings.retentionDelayHours,
                            values: const [1, 6, 12, 24, 48, 72, 168, 720],
                            label: (value) => value < 24
                                ? l10n.delayHours(value)
                                : value < 168
                                ? l10n.delayDays(value ~/ 24)
                                : value == 168
                                ? l10n.delayOneWeek
                                : l10n.delayDays(30),
                            onChanged: (value) => _update(
                              settings.copyWith(retentionDelayHours: value),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _StorageSettingsTile extends StatelessWidget {
  const _StorageSettingsTile({required this.snapshot});

  final DownloadStorageSnapshot? snapshot;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      leading: Icon(
        snapshot?.isLowStorage == true
            ? Icons.warning_amber_rounded
            : Icons.storage_rounded,
      ),
      title: Text(context.l10n.manageDownloadStorage),
      subtitle: Text(
        snapshot == null
            ? context.l10n.calculatingStorage
            : context.l10n.storageAcrossEpisodes(
                formatBytes(snapshot!.totalBytes),
                snapshot!.items.length,
              ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const DownloadStorageScreen()),
      ),
    ),
  );
}

class _RuleDropdown<T> extends StatelessWidget {
  const _RuleDropdown({
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    required this.onChanged,
  });

  final String title;
  final T value;
  final List<T> values;
  final String Function(T value) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    trailing: DropdownButton<T>(
      value: value,
      items: values
          .map(
            (value) =>
                DropdownMenuItem<T>(value: value, child: Text(label(value))),
          )
          .toList(),
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    ),
  );
}
