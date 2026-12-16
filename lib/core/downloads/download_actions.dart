import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../l10n.dart';
import '../database/app_database.dart';
import 'download_models.dart';

Future<void> startDownloadWithCellularConfirmation(
  BuildContext context,
  WidgetRef ref,
  EpisodeRecord episode,
) async {
  try {
    await _startDownloadWithCellularConfirmation(context, ref, episode);
  } on DownloadException catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(error.message)));
  }
}

Future<void> _startDownloadWithCellularConfirmation(
  BuildContext context,
  WidgetRef ref,
  EpisodeRecord episode,
) async {
  final manager = ref.read(downloadManagerProvider);
  try {
    await manager.start(episode);
  } on CellularDownloadConfirmationRequired {
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.cellularDownloadQuestion),
        content: Text(dialogContext.l10n.cellularDownloadBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(dialogContext.l10n.download),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await manager.start(episode, allowCellular: true);
    }
  }
}
