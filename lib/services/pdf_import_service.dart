import 'dart:io';

import 'package:file_picker/file_picker.dart' as fp;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ImportedPdf {
  final String title;
  final String localPath;
  final int sizeBytes;

  const ImportedPdf({
    required this.title,
    required this.localPath,
    required this.sizeBytes,
  });
}

/// An error with a message that can be shown directly to the user.
class PdfImportException implements Exception {
  final String message;
  const PdfImportException(this.message);

  @override
  String toString() => message;
}

class PdfImportService {
  /// Opens the system file picker, copies the chosen PDF into the app's
  /// documents folder and returns its metadata.
  ///
  /// Returns null when the user cancels. Throws [PdfImportException] with a
  /// user-readable message when the import cannot be completed.
  Future<ImportedPdf?> pickAndImportPdf() async {
    if (kIsWeb) {
      throw const PdfImportException(
        'PDF import is not available in the web version yet.',
      );
    }

    final fp.FilePickerResult? result = await fp.FilePicker.pickFiles(
      type: fp.FileType.custom,
      allowedExtensions: const ['pdf'],
      allowMultiple: false,
      // Native platforms return a file path, so we do not need to load the
      // whole PDF into memory.
      withData: false,
    );

    if (result == null || result.files.isEmpty) {
      debugPrint('PdfImportService: picker cancelled or empty');
      return null;
    }

    final picked = result.files.single;
    final sourcePath = picked.path;
    if (sourcePath == null) {
      throw PdfImportException(
        'Could not access "${picked.name}". Please try another file.',
      );
    }

    final source = File(sourcePath);
    if (!await source.exists()) {
      throw PdfImportException(
        'The selected file "${picked.name}" could not be read.',
      );
    }

    if (!await _looksLikePdf(source)) {
      throw PdfImportException('"${picked.name}" is not a valid PDF file.');
    }

    final docsDir = await getApplicationDocumentsDirectory();
    final pdfDir = Directory(p.join(docsDir.path, 'marginalia_pdfs'));
    if (!await pdfDir.exists()) {
      await pdfDir.create(recursive: true);
    }

    final safeName = picked.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final destPath = p.join(pdfDir.path, '${stamp}_$safeName');

    final File copied;
    try {
      copied = await source.copy(destPath);
    } on FileSystemException catch (e) {
      debugPrint('PdfImportService copy failed: $e');
      throw PdfImportException(
        'Could not copy "${picked.name}" into the app: ${e.message}',
      );
    }

    return ImportedPdf(
      title: p.basenameWithoutExtension(picked.name),
      localPath: copied.path,
      sizeBytes: await copied.length(),
    );
  }

  /// PDF files start with "%PDF-" (some have leading junk, so search the
  /// first kilobyte).
  Future<bool> _looksLikePdf(File file) async {
    final raf = await file.open();
    try {
      final bytes = await raf.read(1024);
      return String.fromCharCodes(bytes).contains('%PDF-');
    } finally {
      await raf.close();
    }
  }
}
