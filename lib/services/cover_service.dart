import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

class CoverService {
  final ImagePicker _picker = ImagePicker();

  /// Opens the camera or gallery.
  /// Returns the path of a temporary image, or null if the user cancelled.
  Future<String?> pickCover(ImageSource source) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 1800,
      imageQuality: 85,
    );
    return picked?.path;
  }

  /// Copies a picked photo into the app's covers folder.
  Future<String> saveCover(String bookId, String tempPath) async {
    final dir = await _coversDir();
    final copied = await File(tempPath).copy(p.join(dir.path, '$bookId.jpg'));
    return copied.path;
  }

  /// Returns the path of a cover made earlier, or null if there is none.
  Future<String?> existingPdfCover(String bookId) async {
    final dir = await _coversDir();
    final file = File(p.join(dir.path, '${bookId}_pdf.png'));
    return await file.exists() ? file.path : null;
  }

  /// Makes a cover image from page 1 of a PDF.
  /// Returns the saved PNG path, or null if it could not be made.
  Future<String?> renderPdfCover(String bookId, String pdfPath) async {
    PdfDocument? document;
    try {
      document = await PdfDocument.openFile(pdfPath);
      if (document.pages.isEmpty) return null;

      final page = document.pages[0];
      const targetWidth = 600.0;
      final targetHeight = targetWidth * page.height / page.width;

      final rendered = await page.render(
        fullWidth: targetWidth,
        fullHeight: targetHeight,
      );
      if (rendered == null) return null;

      try {
        final image = await rendered.createImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (bytes == null) return null;

        final dir = await _coversDir();
        final file = File(p.join(dir.path, '${bookId}_pdf.png'));
        await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
        return file.path;
      } finally {
        rendered.dispose();
      }
    } catch (e, st) {
      debugPrint('PDF cover failed: $e\n$st');
      return null;
    } finally {
      document?.dispose();
    }
  }

  Future<Directory> _coversDir() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, 'marginalia_covers'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }
}
