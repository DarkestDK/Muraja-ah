import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/hifz_models.dart';
import '../utils/date_utils.dart';

class BackupFormatException implements Exception {
  final String message;
  const BackupFormatException(this.message);

  @override
  String toString() => message;
}

class ParsedBackup {
  final String exportedAt;
  final StudyPlan? studyPlan;
  final List<SectionLog> sectionLogs;
  final List<FineRecord> fines;
  final List<HifzNote> notes;
  final Map<String, String> appPrefs;
  final List<ExtraLessonLog> extraLessons;

  const ParsedBackup({
    required this.exportedAt,
    required this.studyPlan,
    required this.sectionLogs,
    required this.fines,
    required this.notes,
    required this.appPrefs,
    this.extraLessons = const [],
  });

  String get summaryText {
    final parts = <String>[
      if (studyPlan != null) 'Plan (${studyPlan!.targetDays}d)',
      '${sectionLogs.length} ${sectionLogs.length == 1 ? 'log' : 'logs'}',
      if (extraLessons.isNotEmpty)
        '${extraLessons.length} ${extraLessons.length == 1 ? 'extra lesson' : 'extra lessons'}',
      '${fines.length} ${fines.length == 1 ? 'fine' : 'fines'}',
      '${notes.length} ${notes.length == 1 ? 'note' : 'notes'}',
    ];
    return parts.join(', ');
  }
}

class BackupExportResult {
  final bool savedViaSystem;
  final bool cancelled;
  final String? location;
  final String jsonContent;
  final String fileName;

  const BackupExportResult({
    required this.savedViaSystem,
    required this.cancelled,
    required this.location,
    required this.jsonContent,
    required this.fileName,
  });
}

class AutoBackupResult {
  final bool success;
  final String? location;
  final bool usedCustomFolder;
  final bool permissionError;
  final String? errorMessage;

  const AutoBackupResult({
    required this.success,
    this.location,
    this.usedCustomFolder = false,
    this.permissionError = false,
    this.errorMessage,
  });
}

class AutoBackupFolderInfo {
  final bool hasCustomFolder;
  final String? displayName;
  final bool hasWritePermission;

  const AutoBackupFolderInfo({
    required this.hasCustomFolder,
    this.displayName,
    this.hasWritePermission = false,
  });
}

class BackupService {
  static const String appSignature = 'murajaah_hifz';
  static const int currentSchemaVersion = 3;
  static const String autoBackupFolderName = "Muraja'ah";
  static const String autoBackupFileName = 'murajaah_auto_backup.json';
  static const MethodChannel _channel = MethodChannel('murajaah_hifz/backup');

  static String defaultFileName(DateTime now) {
    return 'murajaah_backup_${AppDateUtils.toDateKey(now)}.json';
  }

  static String encodeBackup({
    required Map<String, dynamic> dbData,
    required DateTime now,
  }) {
    final payload = <String, dynamic>{
      'app': appSignature,
      'schemaVersion': currentSchemaVersion,
      'exportedAt': now.toIso8601String(),
      'studyPlan': dbData['studyPlan'],
      'sectionLogs': dbData['sectionLogs'] ?? const [],
      'fines': dbData['fines'] ?? const [],
      'notes': dbData['notes'] ?? const [],
      'appPrefs': dbData['appPrefs'] ?? const {},
      'extraLessons': dbData['extraLessons'] ?? const [],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static ParsedBackup parseAndValidate(String rawJson) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      throw const BackupFormatException('Backup file is empty.');
    }

    final Object? decoded;
    try {
      decoded = json.decode(trimmed);
    } catch (_) {
      throw const BackupFormatException('Invalid JSON format.');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const BackupFormatException('Backup root must be a JSON object.');
    }

    final app = decoded['app'];
    if (app != null && app != appSignature) {
      throw BackupFormatException(
        'This file belongs to "$app", not Muraja\'ah.',
      );
    }

    final version = decoded['schemaVersion'];
    if (version is int && version > currentSchemaVersion) {
      throw BackupFormatException(
        'Backup version $version is newer than this app supports.',
      );
    }

    final hasKnownKey = decoded.containsKey('studyPlan') ||
        decoded.containsKey('sectionLogs') ||
        decoded.containsKey('fines') ||
        decoded.containsKey('notes') ||
        decoded.containsKey('appPrefs');
    if (!hasKnownKey) {
      throw const BackupFormatException(
        'File does not contain valid Muraja\'ah backup data.',
      );
    }

    StudyPlan? plan;
    try {
      final rawPlan = decoded['studyPlan'];
      if (rawPlan != null) {
        if (rawPlan is! Map<String, dynamic>) {
          throw const BackupFormatException('Invalid studyPlan entry.');
        }
        plan = StudyPlan.fromMap(rawPlan);
      }

      final logs = <SectionLog>[];
      final rawLogs = decoded['sectionLogs'];
      if (rawLogs is List) {
        for (final item in rawLogs) {
          if (item is! Map<String, dynamic>) {
            throw const BackupFormatException('Invalid sectionLogs entry.');
          }
          logs.add(SectionLog.fromMap(item));
        }
      }

      final fines = <FineRecord>[];
      final rawFines = decoded['fines'];
      if (rawFines is List) {
        for (final item in rawFines) {
          if (item is! Map<String, dynamic>) {
            throw const BackupFormatException('Invalid fines entry.');
          }
          fines.add(FineRecord.fromMap(item));
        }
      }

      final notes = <HifzNote>[];
      final rawNotes = decoded['notes'];
      if (rawNotes is List) {
        for (final item in rawNotes) {
          if (item is! Map<String, dynamic>) {
            throw const BackupFormatException('Invalid notes entry.');
          }
          notes.add(HifzNote.fromMap(item));
        }
      }

      final prefs = <String, String>{};
      final rawPrefs = decoded['appPrefs'];
      if (rawPrefs is Map) {
        for (final entry in rawPrefs.entries) {
          prefs[entry.key.toString()] = entry.value?.toString() ?? '';
        }
      }

      final extraLessons = <ExtraLessonLog>[];
      final rawExtras = decoded['extraLessons'];
      if (rawExtras is List) {
        for (final item in rawExtras) {
          if (item is! Map<String, dynamic>) {
            throw const BackupFormatException('Invalid extraLessons entry.');
          }
          extraLessons.add(ExtraLessonLog.fromMap(item));
        }
      }

      return ParsedBackup(
        exportedAt: (decoded['exportedAt'] as String?) ?? '',
        studyPlan: plan,
        sectionLogs: logs,
        fines: fines,
        notes: notes,
        appPrefs: prefs,
        extraLessons: extraLessons,
      );
    } on BackupFormatException {
      rethrow;
    } catch (e) {
      throw BackupFormatException('Backup data is corrupted or incomplete: $e');
    }
  }

  /// Opens the native OS save/share sheet for [jsonContent].
  /// Falls back to writing inside the app documents directory if no native
  /// handler is available (e.g., desktop/test runners).
  static Future<BackupExportResult> exportToFile({
    required String fileName,
    required String jsonContent,
  }) async {
    try {
      final result = await _channel.invokeMethod<String>(
        'saveBackupFile',
        {'fileName': fileName, 'content': jsonContent},
      );
      if (result == null) {
        return BackupExportResult(
          savedViaSystem: false,
          cancelled: true,
          location: null,
          jsonContent: jsonContent,
          fileName: fileName,
        );
      }
      return BackupExportResult(
        savedViaSystem: true,
        cancelled: false,
        location: result,
        jsonContent: jsonContent,
        fileName: fileName,
      );
    } on MissingPluginException {
      // Fallback for non-mobile runners
      final dir = await getApplicationDocumentsDirectory();
      final outPath = p.join(dir.path, fileName);
      final file = File(outPath);
      await file.writeAsString(jsonContent, flush: true);
      return BackupExportResult(
        savedViaSystem: false,
        cancelled: false,
        location: outPath,
        jsonContent: jsonContent,
        fileName: fileName,
      );
    }
  }

  /// Opens the native OS file picker and returns the JSON string contents,
  /// or `null` if cancelled by the user.
  static Future<String?> pickBackupFile() async {
    return _channel.invokeMethod<String>('pickBackupFile');
  }

  /// Writes and overwrites the single automatic backup file inside the
  /// dedicated `Muraja'ah` folder (using the persisted SAF folder if granted,
  /// or app storage fallback otherwise). Never throws on expected I/O or
  /// permission errors.
  static Future<AutoBackupResult> saveAutoBackup({
    required String jsonContent,
    String folderName = autoBackupFolderName,
    String fileName = autoBackupFileName,
  }) async {
    if (!Platform.isAndroid) {
      return const AutoBackupResult(
        success: false,
        errorMessage: 'Auto-backup storage is only configured on Android.',
      );
    }
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'writeAutoBackup',
        {
          'folderName': folderName,
          'fileName': fileName,
          'content': jsonContent,
        },
      );
      if (raw == null) {
        return const AutoBackupResult(
          success: false,
          errorMessage: 'Backup returned no result.',
        );
      }
      return AutoBackupResult(
        success: raw['ok'] == true,
        location: raw['location'] as String?,
        usedCustomFolder: raw['usedCustomFolder'] == true,
        permissionError: raw['permissionError'] == true,
        errorMessage: raw['errorMessage'] as String?,
      );
    } on MissingPluginException {
      return const AutoBackupResult(
        success: false,
        errorMessage: 'Auto-backup storage unavailable on this platform.',
      );
    } on PlatformException catch (e) {
      return AutoBackupResult(
        success: false,
        permissionError: e.code == 'PERMISSION_LOST',
        errorMessage: e.message ?? 'Automatic backup failed.',
      );
    } catch (e) {
      return AutoBackupResult(
        success: false,
        errorMessage: 'Automatic backup failed: $e',
      );
    }
  }

  /// Lets the user choose a persistent SAF folder for automatic backups.
  /// Returns the selected folder display label, or `null` if cancelled.
  static Future<String?> pickAutoBackupFolder({
    String folderName = autoBackupFolderName,
  }) async {
    return _channel.invokeMethod<String>(
      'pickAutoBackupFolder',
      {'folderName': folderName},
    );
  }

  /// Reads metadata about the currently configured automatic backup folder.
  static Future<AutoBackupFolderInfo> getAutoBackupFolder({
    String folderName = autoBackupFolderName,
  }) async {
    if (!Platform.isAndroid) {
      return const AutoBackupFolderInfo(hasCustomFolder: false);
    }
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getAutoBackupFolder',
        {'folderName': folderName},
      );
      if (raw == null) {
        return const AutoBackupFolderInfo(hasCustomFolder: false);
      }
      return AutoBackupFolderInfo(
        hasCustomFolder: raw['hasCustomFolder'] == true,
        displayName: raw['displayName'] as String?,
        hasWritePermission: raw['hasWritePermission'] == true,
      );
    } on MissingPluginException {
      return const AutoBackupFolderInfo(hasCustomFolder: false);
    } catch (_) {
      return const AutoBackupFolderInfo(hasCustomFolder: false);
    }
  }

  /// Ensures the user-accessible `Muraja'ah` folder exists in device storage.
  static Future<String?> ensureBackupFolder({
    String folderName = autoBackupFolderName,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>(
        'ensureBackupFolder',
        {'folderName': folderName},
      );
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Searches for an existing backup file in the `Muraja'ah` folder on startup/reinstall.
  static Future<({String content, String location})?> findExistingBackup({
    String folderName = autoBackupFolderName,
    String fileName = autoBackupFileName,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'findExistingBackup',
        {
          'folderName': folderName,
          'fileName': fileName,
        },
      );
      if (raw == null) return null;
      final content = raw['content'] as String?;
      if (content == null || content.trim().isEmpty) return null;
      return (
        content: content,
        location: (raw['location'] as String?) ?? "Documents/$folderName/$fileName",
      );
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Clears any saved custom SAF folder so automatic backups revert to the
  /// default user-accessible `Documents/Muraja'ah` folder.
  static Future<void> clearAutoBackupFolder() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('clearAutoBackupFolder');
    } on MissingPluginException {
      // No-op on non-mobile runners
    }
  }
}
