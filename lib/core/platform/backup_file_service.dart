import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// Platform adapter for saving and selecting JSON backup files.
abstract interface class BackupFileService {
  /// Saves [bytes] as a JSON file named [fileName].
  ///
  /// Returns the saved path/URI or file name, or `null` if the user cancelled.
  Future<String?> saveJson({
    required String fileName,
    required Uint8List bytes,
  });

  /// Prompts the user to pick a JSON backup file and returns its raw bytes,
  /// or `null` if the user cancelled.
  Future<Uint8List?> pickJson();
}

/// Cross-platform implementation backed by `file_picker` v13.
///
/// Uses Android's Storage Access Framework on device and browser
/// download/upload dialogs on Web. Calls invoke `FilePicker` directly so
/// browser user-gesture restrictions do not block downloads.
final class FilePickerBackupFileService implements BackupFileService {
  const FilePickerBackupFileService();

  @override
  Future<String?> saveJson({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final String normalizedName = fileName.toLowerCase().endsWith('.json')
        ? fileName
        : '$fileName.json';

    final Uri? savedUri = await FilePicker.saveFile(
      fileName: normalizedName,
      bytes: bytes,
      mimeType: 'application/json',
    );
    if (savedUri == null) return null;

    if (kIsWeb) {
      return normalizedName;
    }
    if (savedUri.scheme == 'file') {
      return savedUri.toFilePath();
    }
    return savedUri.toString();
  }

  @override
  Future<Uint8List?> pickJson() async {
    final PlatformFile? file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const <String>['json'],
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}

/// Creates the appropriate [BackupFileService] for the current runtime.
BackupFileService createBackupFileService() {
  return const FilePickerBackupFileService();
}
