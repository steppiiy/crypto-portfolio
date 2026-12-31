import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Saves and opens a backup JSON through the system file dialog (SAF).
///
/// No storage permission is required: the user picks the file themselves.
class BackupIo {
  const BackupIo();

  /// Returns false if the user cancelled the save dialog.
  Future<bool> saveFile({
    required String fileName,
    required String contents,
  }) async {
    final result = await FilePicker.platform.saveFile(
      dialogTitle: 'Esporta backup',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: Uint8List.fromList(utf8.encode(contents)),
    );
    return result != null;
  }

  /// Returns the file text, or null if the user cancelled.
  Future<String?> pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Ripristina backup',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes != null) return utf8.decode(bytes);
    final path = file.path;
    if (path == null || path.isEmpty) return null;
    return File(path).readAsString();
  }
}
