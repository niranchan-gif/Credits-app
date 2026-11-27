import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../database/db_helper.dart';
import '../providers/loan_provider.dart';
import '../services/google_drive_service.dart';
import '../services/legacy_drive_backup_migration_service.dart';
import '../utils/app_colors.dart';
import '../widgets/progress_dialog.dart';
import 'app_lock_wrapper.dart';
import 'auth/sign_in_screen.dart';
import 'main_navigation_screen.dart';

/// Simple, user-friendly backup reconnection screen shown after sign-in/update
/// when a backup folder hasn't been linked yet.
///
/// Automatically connects and restores if an accessible backup is found.
/// Only prompts the user (with plain, non-technical choices) if no accessible
/// backup is found automatically.
class DriveFolderSelectionScreen extends StatefulWidget {
  final bool isMandatory;

  const DriveFolderSelectionScreen({
    super.key,
    this.isMandatory = true,
  });

  @override
  State<DriveFolderSelectionScreen> createState() =>
      _DriveFolderSelectionScreenState();
}

class _DriveFolderSelectionScreenState
    extends State<DriveFolderSelectionScreen> {
  final _migrationService = LegacyDriveBackupMigrationService();
  final _driveService = GoogleDriveService();

  bool _isChecking = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _autoConnectOrPrompt();
  }

  Future<void> _autoConnectOrPrompt() async {
    setState(() {
      _isChecking = true;
      _error = null;
    });

    try {
      final folders = await _migrationService.listAccessibleFoldersWithBackups();

      // 1. If a folder with an encrypted backup is already accessible,
      //    auto-connect & restore it with zero user effort.
      final withBackup = folders.where((f) => f.hasEncryptedBackup).toList();
      if (withBackup.isNotEmpty) {
        final target = withBackup.first;
        await _migrationService.selectAndValidateFolder(
          target.id,
          preferredBackupFileId: target.encryptedBackups.first.id,
        );
        if (mounted) {
          await context.read<LoanProvider>().loadBorrowers();
          _finishNavigation();
        }
        return;
      }

      // 2. No accessible backup found: show the simple 2-button choice.
      if (mounted) {
        setState(() => _isChecking = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not check Google Drive. Please check your internet connection.';
          _isChecking = false;
        });
      }
    }
  }

  Future<void> _pickBackupFile() async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty || picked.first.path == null) return;

    final filePath = picked.first.path!;
    if (!mounted) return;

    bool ok = false;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ProgressDialog(
        title: 'Restoring Backup',
        successMessage: 'Data Restored',
        errorMessage: 'Restore Failed',
        action: (updateProgress) async {
          updateProgress(0.15, 'Reading backup...');
          final state = await _migrationService.importAndMigrateFromFile(
            filePath,
            onProgress: (mState, msg) {
              final p = switch (mState) {
                MigrationState.downloading => 0.25,
                MigrationState.decrypting => 0.4,
                MigrationState.restoring => 0.6,
                MigrationState.uploading => 0.8,
                MigrationState.verifying => 0.92,
                MigrationState.completed => 1.0,
                _ => 0.5,
              };
              updateProgress(p, msg);
            },
          );
          if (state != MigrationState.completed) {
            throw Exception('The selected file is not a valid backup for this account.');
          }
          if (mounted) {
            await context.read<LoanProvider>().loadBorrowers();
          }
          ok = true;
        },
      ),
    );

    if (ok && mounted) {
      _finishNavigation();
    }
  }

  Future<void> _continueWithoutOldBackup() async {
    if (!mounted) return;
    bool ok = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ProgressDialog(
        title: 'Setting Up Cloud Sync',
        successMessage: 'Ready',
        errorMessage: 'Setup Failed',
        action: (updateProgress) async {
          updateProgress(0.5, 'Connecting Google Drive...');
          await _migrationService.createAndSelectNewFolder();
          if (mounted) {
            await context.read<LoanProvider>().loadBorrowers();
          }
          updateProgress(1.0, 'Done!');
          ok = true;
        },
      ),
    );

    if (ok && mounted) {
      _finishNavigation();
    }
  }

  Future<void> _switchAccount() async {
    await _driveService.disconnectAccount();
    await DBHelper().switchDatabase();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => SignInScreen(isMandatoryMigration: widget.isMandatory),
      ),
      (route) => false,
    );
  }

  void _finishNavigation() {
    if (widget.isMandatory) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const AppLockWrapper(child: MainNavigationScreen()),
        ),
        (route) => false,
      );
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.textPrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondary;
    final email = _driveService.currentUser?.email ?? '';

    return PopScope(
      canPop: !widget.isMandatory,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.isMandatory,
          elevation: 0,
          backgroundColor: Colors.transparent,
          actions: [
            TextButton(
              onPressed: _switchAccount,
              child: const Text('Switch Account'),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
            child: _isChecking
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(color: AppColors.accent),
                        const SizedBox(height: 20),
                        Text(
                          'Checking your Google Drive backup...',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: textColor),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.wifiOff, size: 48, color: AppColors.error),
                            const SizedBox(height: 16),
                            Text(
                              _error!,
                              style: TextStyle(fontSize: 15, color: textColor),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton(
                              onPressed: _autoConnectOrPrompt,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.accent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text('Try Again'),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(LucideIcons.cloud, size: 48, color: AppColors.accent),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Restore Cloud Backup?',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: textColor),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'If you already have a backup on Google Drive${email.isNotEmpty ? ' ($email)' : ''}, '
                            'tap below to select it. Otherwise, continue to start syncing your current data.',
                            style: TextStyle(fontSize: 14, height: 1.5, color: subtextColor),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 32),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton.icon(
                              onPressed: _pickBackupFile,
                              icon: const Icon(LucideIcons.folderOpen, size: 18),
                              label: const Text(
                                'Select Backup from Google Drive',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.accent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: TextButton(
                              onPressed: _continueWithoutOldBackup,
                              child: Text(
                                'Continue Without Restoring',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: subtextColor),
                              ),
                            ),
                          ),
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}
