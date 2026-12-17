import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../providers.dart';
import '../developer/background_sync_status_screen.dart';
import 'api_key_dialog.dart';
import '../downloads/download_settings_screen.dart';
import '../downloads/download_storage_screen.dart';
import '../shared/artwork.dart';

/// Reached from the avatar in the bottom bar.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final preferences = ref.watch(appPreferencesProvider);
    final tokens = PodpineTokens.of(context);
    final l10n = context.l10n;
    final themeLabel = switch (preferences.themeMode) {
      ThemeMode.system => l10n.themeSystem,
      ThemeMode.light => l10n.themeLight,
      ThemeMode.dark => l10n.themeDark,
    };
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              l10n.settings,
              style: Theme.of(context).textTheme.displaySmall,
            ),
          ),
          SectionHeading(l10n.account),
          _Row(
            label: app.demoMode ? l10n.demoServer : l10n.server,
            value: app.demoMode ? null : (app.serverUrl ?? 'Pinepods'),
          ),
          if (!app.demoMode)
            _Row(
              label: l10n.updateApiKey,
              onTap: () => showApiKeyDialog(context),
            ),
          _Row(
            label: app.demoMode ? l10n.leaveDemo : l10n.disconnectServer,
            color: tokens.danger,
            onTap: () async {
              if (!app.demoMode && !await _confirmDisconnect(context, ref)) {
                return;
              }
              if (!context.mounted) return;
              Navigator.of(context).pop();
              await app.disconnect();
            },
          ),
          SectionHeading(l10n.appearance),
          _Row(
            label: l10n.theme,
            value: themeLabel.toUpperCase(),
            onTap: () => _showThemeDialog(context, ref),
          ),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
            SectionHeading(l10n.playbackSection),
            _Row(
              label: l10n.powerSavingAudio,
              value:
                  (preferences.powerSavingAudio
                          ? l10n.silenceOn
                          : l10n.silenceOff)
                      .toUpperCase(),
              onTap: () => _showPowerSavingDialog(context, ref),
            ),
          ],
          SectionHeading(l10n.downloadsSection),
          _Row(
            label: l10n.automaticDownloadSettings,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DownloadSettingsScreen(),
              ),
            ),
          ),
          _Row(
            label: l10n.downloadStorage,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DownloadStorageScreen(),
              ),
            ),
          ),
          // Diagnostics for development builds only.
          if (kDebugMode) ...[
            SectionHeading(l10n.developer),
            _Row(
              label: l10n.backgroundSyncStatus,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const BackgroundSyncStatusScreen(),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showPowerSavingDialog(BuildContext context, WidgetRef ref) =>
      showDialog<void>(
        context: context,
        builder: (dialogContext) => Consumer(
          builder: (context, ref, _) {
            final preferences = ref.watch(appPreferencesProvider);
            final changed =
                preferences.powerSavingAudio !=
                ref.read(powerSavingAudioInUseProvider);
            return AlertDialog(
              title: Text(context.l10n.powerSavingAudio),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.l10n.powerSavingAudioBody),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: preferences.powerSavingAudio,
                    title: Text(context.l10n.powerSavingAudio),
                    onChanged: preferences.setPowerSavingAudio,
                  ),
                  if (changed)
                    Text(
                      context.l10n.powerSavingAudioRestart,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(MaterialLocalizations.of(context).okButtonLabel),
                ),
              ],
            );
          },
        ),
      );

  Future<void> _showThemeDialog(BuildContext context, WidgetRef ref) async {
    final preferences = ref.read(appPreferencesProvider);
    final selected = await showDialog<ThemeMode>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(dialogContext.l10n.themeDialogTitle),
        children: [
          RadioGroup<ThemeMode>(
            groupValue: preferences.themeMode,
            onChanged: (value) => Navigator.pop(dialogContext, value),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final mode in ThemeMode.values)
                  RadioListTile<ThemeMode>(
                    value: mode,
                    title: Text(switch (mode) {
                      ThemeMode.system => dialogContext.l10n.themeSystem,
                      ThemeMode.light => dialogContext.l10n.themeLight,
                      ThemeMode.dark => dialogContext.l10n.themeDark,
                    }),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (selected != null) await preferences.setThemeMode(selected);
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, this.value, this.color, this.onTap});

  final String label;
  final String? value;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        constraints: const BoxConstraints(minHeight: 56),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: tokens.rule)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: color ?? tokens.ink),
              ),
            ),
            if (value != null)
              Flexible(
                child: Text(
                  value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: tokens.mono(),
                ),
              ),
            if (onTap != null && color == null) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: tokens.graphite),
            ],
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirmDisconnect(BuildContext context, WidgetRef ref) async {
  final unsent = (await ref.read(databaseProvider).pendingMutations()).length;
  if (!context.mounted) return false;
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.disconnectConfirmTitle),
      content: Text(
        [
          l10n.disconnectConfirmBody,
          if (unsent > 0) l10n.disconnectConfirmUnsent(unsent),
        ].join('\n\n'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.disconnect),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
