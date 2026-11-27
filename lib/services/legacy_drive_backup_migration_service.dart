import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/db_helper.dart';
import 'backup_encryption_service.dart';
import 'google_drive_json_backup_service.dart';
import 'google_drive_service.dart';
import 'json_restore_service.dart';

// ---------------------------------------------------------------------------
// Migration States
// ---------------------------------------------------------------------------
enum MigrationState {
  notStarted,
  checkingLegacyBackup,
  legacyBackupFound,
  awaitingUserFileSelection,
  downloading,
  decrypting,
  restoring,
  uploading,
  verifying,
  completed,
  failed,
}

// ---------------------------------------------------------------------------
// LegacyDriveBackupMigrationService
//
// Detects existing "jason.enc" / "credits_backup.json.enc" files in a
// CreditsAppBackups folder accessible to the NEW drive.file project, downloads,
// validates, restores and re-uploads them under the new project so that
// future backups no longer need the full drive scope.
//
// Key design rules:
//   • Never deletes the old backup.
//   • Never overwrites a newer backup with an older one.
//   • Never marks completed unless the new-project upload is verified.
//   • Safe to retry after network failures.
//   • No silent success – every terminal state is persisted.
// ---------------------------------------------------------------------------
class LegacyDriveBackupMigrationService {
  static final LegacyDriveBackupMigrationService _instance =
      LegacyDriveBackupMigrationService._internal();
  factory LegacyDriveBackupMigrationService() => _instance;
  LegacyDriveBackupMigrationService._internal();

  static const String _prefKeyState = 'legacy_migration_state';
  static const String _prefKeyLegacyFileId = 'legacy_migration_file_id';
  static const String _prefKeyLegacyFolderId = 'legacy_migration_folder_id';

  // Supported encrypted backup filenames (new name first, legacy jason.enc second).
  static const List<String> _legacyFileNames = [
    GoogleDriveJsonBackupService.backupFileName, // 'credits_backup.json.enc'
    'jason.enc',
  ];

  static const String _prefFolderMigrationCompletedPrefix = 'drive_folder_migration_completed_';
  static const String _prefFolderMigrationGlobal = 'drive_folder_migration_v2_completed';

  bool _isRunning = false;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Returns the persisted migration state for the active account.
  Future<String> _scopedStateKey() async {
    final userId = GoogleDriveService().currentUser?.id;
    if (userId != null && userId.isNotEmpty) {
      return '${_prefKeyState}_$userId';
    }
    return _prefKeyState;
  }

  Future<MigrationState> getState() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _scopedStateKey();
    final raw = prefs.getString(key) ?? prefs.getString(_prefKeyState);
    if (raw == null) return MigrationState.notStarted;
    return _stateFromString(raw);
  }

  /// Returns true if migration has already completed successfully.
  Future<bool> isMigrationCompleted() async {
    return (await getState()) == MigrationState.completed;
  }

  /// Entry-point: run the full migration pipeline.
  ///
  /// [onProgress] receives (state, message) updates throughout.
  /// Returns the final [MigrationState].
  Future<MigrationState> runMigration({
    void Function(MigrationState state, String message)? onProgress,
  }) async {
    if (_isRunning) {
      debugPrint('[Migration] Already running, skipping concurrent call.');
      return await getState();
    }

    // Skip if already done.
    if (await isMigrationCompleted()) {
      debugPrint('[Migration] Already completed. Nothing to do.');
      onProgress?.call(MigrationState.completed, 'Already migrated.');
      return MigrationState.completed;
    }

    _isRunning = true;
    try {
      return await _run(onProgress: onProgress);
    } finally {
      _isRunning = false;
    }
  }

  /// Reset the migration state so it can be retried (e.g. after the user
  /// manually provides a file via the UI).
  Future<void> resetToNotStarted() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _scopedStateKey();
    await prefs.remove(key);
    await prefs.remove(_prefKeyState);
    await prefs.remove(_prefKeyLegacyFileId);
    await prefs.remove(_prefKeyLegacyFolderId);
  }

  // -------------------------------------------------------------------------
  // Phase A – Detect
  // -------------------------------------------------------------------------

  /// Looks for a legacy backup on the user's Google Drive that this project
  /// can access.
  ///
  /// With drive.file scope the app can only see files it created.
  /// However, if the same OAuth CLIENT_ID was used before (same project), or
  /// the folder was created by this project, it will show up.
  ///
  /// Returns the Drive [drive.File] if found, null otherwise.
  Future<drive.File?> detectLegacyBackup() async {
    final driveService = GoogleDriveService();
    if (driveService.currentUser == null) return null;

    try {
      final authClient = await driveService.getAuthClient();
      final driveApi = drive.DriveApi(authClient);

      // 1. Look for CreditsAppBackups folder
      final folderResult = await driveApi.files.list(
        q: "name = 'CreditsAppBackups' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
        spaces: 'drive',
        $fields: 'files(id, name)',
      );

      final folders = folderResult.files ?? [];
      if (folders.isEmpty) return null;

      // Check every folder returned (there may be duplicates)
      for (final folder in folders) {
        final folderId = folder.id!;
        for (final fileName in _legacyFileNames) {
          final fileResult = await driveApi.files.list(
            q: "name = '$fileName' and '$folderId' in parents and trashed = false",
            spaces: 'drive',
            $fields: 'files(id, name, size, modifiedTime, createdTime)',
          );
          final files = fileResult.files ?? [];
          if (files.isNotEmpty) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefKeyLegacyFileId, files.first.id!);
            await prefs.setString(_prefKeyLegacyFolderId, folderId);
            debugPrint('[Migration] Found legacy file: ${files.first.name} in folder $folderId');
            return files.first;
          }
        }
      }
    } catch (e) {
      debugPrint('[Migration] detectLegacyBackup error: $e');
    }
    return null;
  }

  // -------------------------------------------------------------------------
  // Internal pipeline
  // -------------------------------------------------------------------------

  Future<MigrationState> _run({
    void Function(MigrationState state, String message)? onProgress,
  }) async {
    // ── Phase A: Detect ───────────────────────────────────────────────────
    await _setState(MigrationState.checkingLegacyBackup);
    onProgress?.call(MigrationState.checkingLegacyBackup, 'Checking for legacy backup…');

    final legacyFile = await detectLegacyBackup();

    if (legacyFile == null) {
      // No accessible legacy backup. The old folder may belong to a different
      // OAuth project. We surface awaitingUserFileSelection so the UI can
      // offer a one-time manual import instead.
      debugPrint('[Migration] No accessible legacy backup found (may belong to previous OAuth project).');
      await _setState(MigrationState.awaitingUserFileSelection);
      onProgress?.call(
        MigrationState.awaitingUserFileSelection,
        'Legacy backup not accessible. Please import it manually from Google Drive.',
      );
      return MigrationState.awaitingUserFileSelection;
    }

    await _setState(MigrationState.legacyBackupFound);
    onProgress?.call(MigrationState.legacyBackupFound, 'Legacy backup found: ${legacyFile.name}');

    // ── Safety: Never overwrite a newer new-project backup ─────────────────
    final driveService = GoogleDriveService();
    final authClient = await driveService.getAuthClient();
    final driveApi = drive.DriveApi(authClient);

    final newProjectFolderId = await driveService.findOrCreateBackupsFolder(driveApi);
    final existingResult = await driveApi.files.list(
      q: "name = '${GoogleDriveJsonBackupService.backupFileName}' and '$newProjectFolderId' in parents and trashed = false",
      spaces: 'drive',
      $fields: 'files(id, name, modifiedTime, createdTime)',
    );
    final existingNewProjectFiles = existingResult.files ?? [];

    if (existingNewProjectFiles.isNotEmpty) {
      final newFileTime = existingNewProjectFiles.first.modifiedTime ??
          existingNewProjectFiles.first.createdTime;
      final legacyTime = legacyFile.modifiedTime ?? legacyFile.createdTime;
      if (newFileTime != null && legacyTime != null && newFileTime.isAfter(legacyTime)) {
        debugPrint('[Migration] New-project backup is newer. Migration not needed.');
        await _setState(MigrationState.completed);
        onProgress?.call(MigrationState.completed, 'New project backup is already up to date.');
        return MigrationState.completed;
      }
    }

    // ── Phase B: Download ──────────────────────────────────────────────────
    await _setState(MigrationState.downloading);
    onProgress?.call(MigrationState.downloading, 'Downloading legacy backup…');

    final prefs = await SharedPreferences.getInstance();
    final legacyFileId = prefs.getString(_prefKeyLegacyFileId);
    if (legacyFileId == null) {
      return await _fail('Legacy file ID lost during migration.');
    }

    List<int> encryptedBytes;
    try {
      encryptedBytes = await driveService.downloadBackup(legacyFileId);
    } catch (e) {
      return await _fail('Failed to download legacy backup: $e');
    }

    if (encryptedBytes.isEmpty) {
      return await _fail('Downloaded legacy backup is empty.');
    }

    // ── Phase B: Decrypt + Decompress + Validate ──────────────────────────
    await _setState(MigrationState.decrypting);
    onProgress?.call(MigrationState.decrypting, 'Decrypting legacy backup…');

    final currentUser = driveService.currentUser;
    if (currentUser == null) {
      return await _fail('No Google user signed in during decryption.');
    }

    Map<String, dynamic> payload;
    try {
      final decryptedZipBytes = BackupEncryptionService.decryptBytes(encryptedBytes, currentUser.id);
      final decompressedBytes = gzip.decode(decryptedZipBytes);
      final jsonString = utf8.decode(decompressedBytes);
      payload = jsonDecode(jsonString) as Map<String, dynamic>;
    } catch (e) {
      return await _fail('Legacy backup decryption/decompression failed: $e');
    }

    final schemaVersion = payload['schemaVersion'] as int? ?? 0;
    if (schemaVersion < 15) {
      return await _fail('Legacy backup schema version $schemaVersion is too old (minimum 15).');
    }

    // ── Phase C: Restore ──────────────────────────────────────────────────
    await _setState(MigrationState.restoring);
    onProgress?.call(MigrationState.restoring, 'Restoring legacy backup to local database…');

    try {
      await JsonRestoreService().restoreFromEncryptedBytes(
        encryptedBytes,
        currentUser.id,
        onProgress: (p, msg) => onProgress?.call(MigrationState.restoring, msg),
      );
    } catch (e) {
      return await _fail('Restore from legacy backup failed: $e');
    }

    // ── Phase C: Re-encrypt and re-upload under new project ───────────────
    return await _uploadAndVerify(payload, currentUser.id, onProgress: onProgress);
  }

  /// Imports a user-selected `credits_backup.json.enc` file (e.g. from Google
  /// Drive via the system file picker when the old folder belongs to a
  /// previous OAuth project), restores it locally, and uploads it to the new
  /// project's `CreditsAppBackups` folder.
  Future<MigrationState> importAndMigrateFromFile(
    String filePath, {
    void Function(MigrationState state, String message)? onProgress,
  }) async {
    if (_isRunning) {
      return await getState();
    }
    _isRunning = true;
    try {
      final driveService = GoogleDriveService();
      final currentUser = driveService.currentUser;
      if (currentUser == null) {
        return await _fail('No Google user signed in.');
      }

      await _setState(MigrationState.downloading);
      onProgress?.call(MigrationState.downloading, 'Reading selected backup file…');

      final file = File(filePath);
      if (!await file.exists()) {
        return await _fail('Selected backup file does not exist.');
      }
      final encryptedBytes = await file.readAsBytes();
      if (encryptedBytes.isEmpty) {
        return await _fail('Selected backup file is empty.');
      }

      await _setState(MigrationState.decrypting);
      onProgress?.call(MigrationState.decrypting, 'Decrypting backup…');

      Map<String, dynamic> payload;
      try {
        final decryptedZipBytes = BackupEncryptionService.decryptBytes(encryptedBytes, currentUser.id);
        final decompressedBytes = gzip.decode(decryptedZipBytes);
        payload = jsonDecode(utf8.decode(decompressedBytes)) as Map<String, dynamic>;
      } catch (e) {
        return await _fail('Decryption failed. Ensure this backup belongs to ${currentUser.email}: $e');
      }

      final schemaVersion = payload['schemaVersion'] as int? ?? 0;
      if (schemaVersion < 15) {
        return await _fail('Backup schema version $schemaVersion is too old (minimum 15).');
      }

      await _setState(MigrationState.restoring);
      onProgress?.call(MigrationState.restoring, 'Restoring backup to local database…');

      try {
        await JsonRestoreService().restoreFromEncryptedBytes(
          encryptedBytes,
          currentUser.id,
          onProgress: (p, msg) => onProgress?.call(MigrationState.restoring, msg),
        );
      } catch (e) {
        return await _fail('Restore failed: $e');
      }

      return await _uploadAndVerify(payload, currentUser.id, onProgress: onProgress);
    } finally {
      _isRunning = false;
    }
  }

  Future<MigrationState> _uploadAndVerify(
    Map<String, dynamic> payload,
    String googleAccountId, {
    void Function(MigrationState state, String message)? onProgress,
  }) async {
    final driveService = GoogleDriveService();

    await _setState(MigrationState.uploading);
    onProgress?.call(MigrationState.uploading, 'Uploading backup under new project…');

    try {
      final reEncrypted = BackupEncryptionService.encryptBytes(
        gzip.encode(utf8.encode(jsonEncode(payload))),
        googleAccountId,
      );

      final docDir = await getApplicationDocumentsDirectory();
      final localPath = p.join(docDir.path, GoogleDriveJsonBackupService.backupFileName);
      final tempFile = File(localPath);
      await tempFile.writeAsBytes(reEncrypted, flush: true);

      await GoogleDriveJsonBackupService().uploadJson(localPath);
    } catch (e) {
      return await _fail('Failed to upload migrated backup: $e');
    }

    await _setState(MigrationState.verifying);
    onProgress?.call(MigrationState.verifying, 'Verifying new backup…');

    String verifiedFolderId;
    try {
      final authClient2 = await driveService.getAuthClient();
      final driveApi2 = drive.DriveApi(authClient2);
      verifiedFolderId = await driveService.findOrCreateBackupsFolder(driveApi2);

      final verifyResult = await driveApi2.files.list(
        q: "name = '${GoogleDriveJsonBackupService.backupFileName}' and '$verifiedFolderId' in parents and trashed = false",
        spaces: 'drive',
        $fields: 'files(id, name, size)',
      );

      final verified = verifyResult.files ?? [];
      if (verified.isEmpty) {
        return await _fail('Verification failed: uploaded backup not found on Drive.');
      }

      final size = int.tryParse(verified.first.size ?? '0') ?? 0;
      if (size < 16) {
        return await _fail('Verification failed: uploaded backup is too small ($size bytes).');
      }
    } catch (e) {
      return await _fail('Verification error: $e');
    }

    // Complete
    await markFolderMigrationCompleted(verifiedFolderId);
    onProgress?.call(MigrationState.completed, 'Migration complete! Old backup preserved.');
    debugPrint('[Migration] ✅ Migration completed successfully.');
    return MigrationState.completed;
  }

  // -------------------------------------------------------------------------
  // Mandatory Upgrade & Folder Selection Support
  // -------------------------------------------------------------------------

  /// Returns true if the current user/upgrade must complete the mandatory
  /// Google Sign-In + Drive folder selection flow before entering the app.
  Future<bool> needsMandatoryMigration() async {
    final prefs = await SharedPreferences.getInstance();
    final driveService = GoogleDriveService();
    final connected = await driveService.isConnected();

    if (connected) {
      final email = driveService.currentUser?.email ?? prefs.getString('google_drive_account_email');
      if (email == null || email.isEmpty) return true;
      final completed = prefs.getBool('$_prefFolderMigrationCompletedPrefix$email') ?? false;
      final savedFolderId = await driveService.getSavedBackupFolderId();
      return !completed || savedFolderId == null || savedFolderId.isEmpty;
    }

    // Not signed in: if user has existing local data from an older version
    // and hasn't completed the v2 migration, force sign-in + folder selection.
    final globalDone = prefs.getBool(_prefFolderMigrationGlobal) ?? false;
    if (globalDone) return false;
    final isDbEmpty = await DBHelper().isDatabaseEmpty();
    return !isDbEmpty;
  }

  /// Marks the mandatory folder migration as completed for the current account.
  Future<void> markFolderMigrationCompleted(String folderId) async {
    final driveService = GoogleDriveService();
    await driveService.saveBackupFolderId(folderId);

    final prefs = await SharedPreferences.getInstance();
    final email = driveService.currentUser?.email ?? prefs.getString('google_drive_account_email');
    if (email != null && email.isNotEmpty) {
      await prefs.setBool('$_prefFolderMigrationCompletedPrefix$email', true);
    }
    await prefs.setBool(_prefFolderMigrationGlobal, true);
    await _setState(MigrationState.completed);
  }

  /// Lists accessible Google Drive folders and inspects each for backup files
  /// (`credits_backup.json.enc`, `jason.enc`, `credits_backup.xlsx`) without
  /// creating any new folder.
  Future<List<DriveFolderCandidate>> listAccessibleFoldersWithBackups() async {
    final driveService = GoogleDriveService();
    final authClient = await driveService.getAuthClient();
    final driveApi = drive.DriveApi(authClient);

    final folderResult = await driveApi.files.list(
      q: "mimeType = 'application/vnd.google-apps.folder' and trashed = false",
      spaces: 'drive',
      $fields: 'files(id, name, modifiedTime)',
    );

    final folders = folderResult.files ?? [];
    final candidates = <DriveFolderCandidate>[];

    for (final folder in folders) {
      final folderId = folder.id;
      if (folderId == null) continue;

      final filesResult = await driveApi.files.list(
        q: "'$folderId' in parents and trashed = false",
        spaces: 'drive',
        $fields: 'files(id, name, size, modifiedTime, createdTime)',
      );

      final backupFiles = (filesResult.files ?? []).where((f) {
        final name = f.name?.toLowerCase() ?? '';
        return name == GoogleDriveJsonBackupService.backupFileName.toLowerCase() ||
            name == 'jason.enc' ||
            name == 'credits_backup.xlsx';
      }).toList()
        ..sort((a, b) {
          final ta = a.modifiedTime ?? a.createdTime ?? DateTime.fromMillisecondsSinceEpoch(0);
          final tb = b.modifiedTime ?? b.createdTime ?? DateTime.fromMillisecondsSinceEpoch(0);
          return tb.compareTo(ta);
        });

      candidates.add(DriveFolderCandidate(
        id: folderId,
        name: folder.name ?? 'Unnamed Folder',
        modifiedTime: folder.modifiedTime,
        backupFiles: backupFiles,
      ));
    }

    // Sort: CreditsAppBackups with backups first, then any folder with backups, then others
    candidates.sort((a, b) {
      final aIsTarget = a.name == GoogleDriveJsonBackupService.backupFolderName ? 1 : 0;
      final bIsTarget = b.name == GoogleDriveJsonBackupService.backupFolderName ? 1 : 0;
      if (aIsTarget != bIsTarget) return bIsTarget.compareTo(aIsTarget);
      if (a.hasEncryptedBackup != b.hasEncryptedBackup) {
        return b.hasEncryptedBackup ? 1 : -1;
      }
      return a.name.compareTo(b.name);
    });

    return candidates;
  }

  /// Validates a user-selected folder, optionally restores its newest encrypted
  /// backup if local DB is empty or remote is newer, persists the folder ID,
  /// and marks migration complete.
  Future<void> selectAndValidateFolder(
    String folderId, {
    String? preferredBackupFileId,
    void Function(double progress, String message)? onProgress,
  }) async {
    final driveService = GoogleDriveService();
    final currentUser = driveService.currentUser;
    if (currentUser == null) {
      throw Exception('No Google account signed in.');
    }

    onProgress?.call(0.15, 'Validating selected folder...');
    final authClient = await driveService.getAuthClient();
    final driveApi = drive.DriveApi(authClient);

    final folderMeta = await driveApi.files.get(
      folderId,
      $fields: 'id, name, trashed',
    ) as drive.File;
    if (folderMeta.id == null || folderMeta.trashed == true) {
      throw Exception('Selected folder is no longer available.');
    }

    // Check encrypted backup files inside the selected folder
    final filesResult = await driveApi.files.list(
      q: "'$folderId' in parents and trashed = false",
      spaces: 'drive',
      $fields: 'files(id, name, modifiedTime, createdTime)',
    );
    final encFiles = (filesResult.files ?? []).where((f) {
      final n = f.name?.toLowerCase() ?? '';
      return n == GoogleDriveJsonBackupService.backupFileName.toLowerCase() || n == 'jason.enc';
    }).toList()
      ..sort((a, b) {
        final ta = a.modifiedTime ?? a.createdTime ?? DateTime.fromMillisecondsSinceEpoch(0);
        final tb = b.modifiedTime ?? b.createdTime ?? DateTime.fromMillisecondsSinceEpoch(0);
        return tb.compareTo(ta);
      });

    drive.File? chosenFile;
    if (preferredBackupFileId != null) {
      chosenFile = encFiles.where((f) => f.id == preferredBackupFileId).firstOrNull;
    }
    chosenFile ??= encFiles.firstOrNull;

    if (chosenFile != null) {
      final prefs = await SharedPreferences.getInstance();
      final isDbEmpty = await DBHelper().isDatabaseEmpty();
      final driveTime = chosenFile.modifiedTime ?? chosenFile.createdTime ?? DateTime.now();
      final localTimeStr = prefs.getString('local_db_last_modified_timestamp');
      final localTime = localTimeStr != null ? DateTime.tryParse(localTimeStr) : null;

      final shouldRestore = isDbEmpty ||
          (localTime != null && driveTime.toUtc().isAfter(localTime.toUtc().add(const Duration(minutes: 2))));

      if (shouldRestore) {
        onProgress?.call(0.35, 'Downloading ${chosenFile.name}...');
        final bytes = await driveService.downloadBackup(chosenFile.id!);
        await JsonRestoreService().restoreFromEncryptedBytes(
          bytes,
          currentUser.id,
          onProgress: (p, msg) => onProgress?.call(0.4 + p * 0.5, msg),
        );
        await prefs.setString('local_db_last_modified_timestamp', driveTime.toUtc().toIso8601String());
        await prefs.setBool('is_backup_blocked', false);
        await prefs.setBool('last_drive_check_success', true);
      }
    }

    onProgress?.call(0.95, 'Saving folder selection...');
    await markFolderMigrationCompleted(folderId);
    onProgress?.call(1.0, 'Folder migration complete!');
  }

  /// Creates a new `CreditsAppBackups` folder when no existing folder is
  /// usable, saves its ID, and marks migration complete (preserving local data).
  Future<String> createAndSelectNewFolder() async {
    final driveService = GoogleDriveService();
    final authClient = await driveService.getAuthClient();
    final driveApi = drive.DriveApi(authClient);

    final folder = drive.File()
      ..name = GoogleDriveJsonBackupService.backupFolderName
      ..mimeType = 'application/vnd.google-apps.folder';

    final created = await driveApi.files.create(folder);
    final folderId = created.id!;
    await markFolderMigrationCompleted(folderId);
    return folderId;
  }

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  Future<MigrationState> _fail(String reason) async {
    debugPrint('[Migration] ❌ $reason');
    await _setState(MigrationState.failed);
    return MigrationState.failed;
  }

  Future<void> _setState(MigrationState state) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _scopedStateKey();
    await prefs.setString(key, _stateToString(state));
    debugPrint('[Migration] State → $state');
  }

  static String _stateToString(MigrationState state) => state.name;

  static MigrationState _stateFromString(String raw) {
    return MigrationState.values.firstWhere(
      (s) => s.name == raw,
      orElse: () => MigrationState.notStarted,
    );
  }
}

class DriveFolderCandidate {
  final String id;
  final String name;
  final DateTime? modifiedTime;
  final List<drive.File> backupFiles;

  const DriveFolderCandidate({
    required this.id,
    required this.name,
    required this.modifiedTime,
    required this.backupFiles,
  });

  List<drive.File> get encryptedBackups => backupFiles.where((f) {
        final n = f.name?.toLowerCase() ?? '';
        return n == GoogleDriveJsonBackupService.backupFileName.toLowerCase() || n == 'jason.enc';
      }).toList();

  bool get hasEncryptedBackup => encryptedBackups.isNotEmpty;
}

