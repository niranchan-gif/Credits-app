import 'dart:convert';
import 'dart:io';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../database/db_helper.dart';
import 'backup_encryption_service.dart';
import 'google_drive_service.dart';
import 'google_drive_json_backup_service.dart';

class JsonRestoreService {
  static final JsonRestoreService _instance = JsonRestoreService._internal();
  factory JsonRestoreService() => _instance;
  JsonRestoreService._internal();

  Future<void> restoreFromDrive({
    void Function(double progress, String message)? onProgress,
  }) async {
    DBHelper.isRestoring = true;
    final currentUser = GoogleDriveService().currentUser;
    if (currentUser == null) throw Exception('No user signed in');

    try {
      onProgress?.call(0.05, 'Connecting to Google Drive...');
      final driveService = GoogleDriveService();
      final authClient = await driveService.getAuthClient();
      final driveApi = drive.DriveApi(authClient);

      onProgress?.call(0.10, 'Locating backup folder...');
      final folderId = await driveService.findBackupsFolder(driveApi);
      if (folderId == null) {
        throw Exception('Backup folder not found on Google Drive.');
      }

      onProgress?.call(0.15, 'Finding backup file...');
      final fileList = await driveApi.files.list(
        q: "parents in '$folderId' and name='${GoogleDriveJsonBackupService.backupFileName}' and trashed=false",
        spaces: 'drive',
        $fields: 'files(id, name)',
      );

      if (fileList.files == null || fileList.files!.isEmpty) {
        throw Exception('Backup file not found in Google Drive.');
      }

      onProgress?.call(0.20, 'Downloading encrypted backup...');
      final fileId = fileList.files!.first.id!;
      final media = await driveApi.files.get(fileId, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
      
      final bytes = <int>[];
      await for (var chunk in media.stream) {
        bytes.addAll(chunk);
      }
      
      if (bytes.isEmpty) throw Exception('Downloaded file is empty.');

      await restoreFromEncryptedBytes(
        bytes,
        currentUser.id,
        onProgress: onProgress,
        progressOffset: 0.40,
      );
    } finally {
      DBHelper.isRestoring = false;
    }
  }

  /// Decrypts, decompresses, validates in a temporary SQLite database, and
  /// atomically swaps the active database from raw encrypted `credits_backup.json.enc` bytes.
  Future<void> restoreFromEncryptedBytes(
    List<int> bytes,
    String googleAccountId, {
    void Function(double progress, String message)? onProgress,
    double progressOffset = 0.0,
  }) async {
    DBHelper.isRestoring = true;
    double scale(double p) => (progressOffset + p * (1.0 - progressOffset)).clamp(0.0, 1.0);

    try {
      if (bytes.isEmpty) throw Exception('Backup file is empty.');

      onProgress?.call(scale(0.05), 'Decrypting backup...');
      final decryptedZipBytes = BackupEncryptionService.decryptBytes(bytes, googleAccountId);

      onProgress?.call(scale(0.15), 'Decompressing data...');
      final decompressedBytes = gzip.decode(decryptedZipBytes);
      final jsonString = utf8.decode(decompressedBytes);
      final payload = jsonDecode(jsonString) as Map<String, dynamic>;

      if ((payload['schemaVersion'] as int? ?? 0) < 15) {
        throw Exception('Backup schema too old. Expected 15 or higher.');
      }

      onProgress?.call(scale(0.25), 'Validating backup structure...');
      final data = payload['data'] as Map<String, dynamic>;
      final databasesDir = await getDatabasesPath();
      final tempDbPath = p.join(databasesDir, 'restore_temp_${DateTime.now().millisecondsSinceEpoch}.db');

      final dbHelper = DBHelper();
      final tempFile = File(tempDbPath);
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      for (final ext in ['-wal', '-shm', '-journal']) {
        final aux = File('$tempDbPath$ext');
        if (await aux.exists()) await aux.delete();
      }

      onProgress?.call(scale(0.35), 'Creating validation database...');
      final tempDb = await dbHelper.createEmptyDatabase(tempDbPath);

      final tables = ['borrowers', 'loans', 'payments', 'investments', 'expenses', 'service_costs', 'day_notes'];

      onProgress?.call(scale(0.45), 'Importing data...');
      final batch = tempDb.batch();
      for (final table in tables) {
        if (data.containsKey(table)) {
          final rows = data[table] as List;
          for (final row in rows) {
            batch.insert(
              table,
              Map<String, dynamic>.from(row),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }
      onProgress?.call(scale(0.65), 'Writing data to database...');
      await batch.commit(noResult: true);

      onProgress?.call(scale(0.75), 'Running integrity check...');
      final integrityCheck = await tempDb.rawQuery('PRAGMA integrity_check');
      if (integrityCheck.first.values.first != 'ok') {
        await tempDb.close();
        throw Exception('Database integrity check failed after importing JSON!');
      }

      try {
        await tempDb.rawQuery('PRAGMA wal_checkpoint(FULL)');
      } catch (_) {}

      await tempDb.close();

      onProgress?.call(scale(0.82), 'Preparing database swap...');
      final currentDbPath = await dbHelper.getCurrentDbPath();
      await dbHelper.closeDatabase();

      final safetyCopyPath = '$currentDbPath.bak';
      if (await File(currentDbPath).exists()) {
        await File(currentDbPath).copy(safetyCopyPath);
      }

      onProgress?.call(scale(0.90), 'Replacing database...');
      try {
        // Remove existing WAL, SHM, and journal files so old logs don't conflict
        for (final ext in ['-wal', '-shm', '-journal']) {
          final aux = File('$currentDbPath$ext');
          if (await aux.exists()) await aux.delete();
        }

        // Copy validated database to current path
        await File(tempDbPath).copy(currentDbPath);
      } catch (e) {
        if (await File(safetyCopyPath).exists()) {
          await File(safetyCopyPath).copy(currentDbPath);
        }
        throw Exception('Failed to replace database: $e');
      } finally {
        // Clean up temporary database files
        try {
          if (await tempFile.exists()) await tempFile.delete();
          for (final ext in ['-wal', '-shm', '-journal']) {
            final aux = File('$tempDbPath$ext');
            if (await aux.exists()) await aux.delete();
          }
        } catch (_) {}
      }

      onProgress?.call(scale(0.97), 'Reopening database...');
      DBHelper.isRestoring = false;
      await dbHelper.database;
      onProgress?.call(1.0, 'Restore complete!');
    } finally {
      DBHelper.isRestoring = false;
    }
  }
}
