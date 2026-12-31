import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/loan_provider.dart';
import '../services/google_drive_service.dart';
import '../services/legacy_drive_backup_migration_service.dart';
import '../utils/app_colors.dart';
import 'progress_dialog.dart';

/// Shows a one-time migration dialog when the app detects a legacy backup that
/// cannot be accessed automatically (awaitingUserFileSelection state).
///
/// The dialog informs the user clearly about what happened and provides two
/// paths forward:
///   1. Skip – continue with existing local data.
///   2. Import – User downloads the jason.enc / credits_backup.json.enc from
///      their old CreditsAppBackups folder and imports it via the app's
///      existing local file restore flow.
class LegacyMigrationDialog extends StatelessWidget {
  /// Called when the user chooses to skip migration.
  final VoidCallback onSkip;

  /// Called when the user wants to import manually.
  final VoidCallback onImportManually;

  const LegacyMigrationDialog({
    super.key,
    required this.onSkip,
    required this.onImportManually,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.cardSurface(isDark);
    final textColor = AppColors.primaryText(isDark);
    final subtextColor = AppColors.secondaryText(isDark);

    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: AppColors.subtleBorder(isDark)),
      ),
      backgroundColor: bg,
      actionsOverflowButtonSpacing: 8,
      title: Row(
        children: [
          Icon(LucideIcons.cloudOff, color: AppColors.warningFor(isDark), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Old Backup Found',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: textColor),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your previous backup (CreditsAppBackups) was created under a different Google '
            'Cloud project and cannot be automatically accessed with the current app.',
            style: TextStyle(fontSize: 13, height: 1.5, color: subtextColor),
          ),
          const SizedBox(height: 12),
          Text(
            'To recover your old data:',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textColor),
          ),
          const SizedBox(height: 6),
          Text(
            '1. Open Google Drive on your phone.\n'
            '2. Go to CreditsAppBackups folder.\n'
            '3. Download credits_backup.json.enc.\n'
            '4. Tap "Import Backup File" below and select it.',
            style: TextStyle(fontSize: 12.5, height: 1.6, color: subtextColor),
          ),
          const SizedBox(height: 10),
          const Text(
            'Your local data is safe and will not be deleted.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: onSkip,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          child: Text(
            'Skip for now',
            style: TextStyle(color: subtextColor, fontSize: 13),
          ),
        ),
        ElevatedButton.icon(
          onPressed: onImportManually,
          icon: const Icon(LucideIcons.folderOpen, size: 16),
          label: const Text('Import Backup File'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentFor(isDark),
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 44),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
        ),
      ],
    );
  }
}

/// Lightweight banner shown in settings / backup screen when migration is pending.
class MigrationPendingBanner extends StatelessWidget {
  final VoidCallback onTap;
  const MigrationPendingBanner({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
        ),
        child: const Row(
          children: [
            Icon(LucideIcons.alertTriangle, color: AppColors.warning, size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Old backup not yet migrated. Tap to recover.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.warning,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Icon(LucideIcons.chevronRight, color: AppColors.warning, size: 16),
          ],
        ),
      ),
    );
  }
}

/// Shows the one-time legacy backup recovery dialog when migration state is
/// `awaitingUserFileSelection` (unless the user already skipped for this account).
Future<void> showLegacyMigrationPromptIfNeeded(
  BuildContext context, {
  bool force = false,
}) async {
  final migrationSvc = LegacyDriveBackupMigrationService();
  final state = await migrationSvc.getState();
  if (state != MigrationState.awaitingUserFileSelection) return;

  final email = GoogleDriveService().currentUser?.email ?? 'default';
  final dismissKey = 'legacy_migration_prompt_dismissed_$email';
  final prefs = await SharedPreferences.getInstance();
  if (!force && (prefs.getBool(dismissKey) ?? false)) return;

  if (!context.mounted) return;

  final shouldImport = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => LegacyMigrationDialog(
      onSkip: () => Navigator.pop(ctx, false),
      onImportManually: () => Navigator.pop(ctx, true),
    ),
  );

  if (shouldImport != true) {
    await prefs.setBool(dismissKey, true);
    return;
  }

  final picked = await FilePicker.pickFiles(type: FileType.any);
  if (picked.isEmpty || picked.first.path == null) {
    return;
  }

  final filePath = picked.first.path!;
  if (!context.mounted) return;

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => ProgressDialog(
      title: 'Migrating Backup',
      successMessage: 'Backup Migrated',
      errorMessage: 'Migration Failed',
      action: (updateProgress) async {
        updateProgress(0.1, 'Reading selected backup...');
        final finalState = await migrationSvc.importAndMigrateFromFile(
          filePath,
          onProgress: (mState, msg) {
            final p = switch (mState) {
              MigrationState.downloading => 0.2,
              MigrationState.decrypting => 0.35,
              MigrationState.restoring => 0.55,
              MigrationState.uploading => 0.80,
              MigrationState.verifying => 0.92,
              MigrationState.completed => 1.0,
              _ => 0.5,
            };
            updateProgress(p, msg);
          },
        );
        if (finalState != MigrationState.completed) {
          throw Exception('Could not migrate selected backup file.');
        }
        if (context.mounted) {
          await context.read<LoanProvider>().loadBorrowers();
        }
      },
    ),
  );
}

