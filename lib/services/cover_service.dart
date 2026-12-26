import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class CoverService {
  final ImagePicker _picker = ImagePicker();

  /// Opens the camera or gallery.
  /// Returns the path of a temporary image, or null if the user cancelled.
  Future<String?> pickCover(ImageSource source) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1200, // smaller photos save space and load faster
      maxHeight: 1800,
      imageQuality: 85,
    );
    return picked?.path;
  }

  /// Copies the temporary image into the app's own folder, named after
  /// the book's id. Returns the new permanent path.
  Future<String> saveCover(String bookId, String tempPath) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, 'marginalia_covers'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final copied = await File(tempPath).copy(p.join(dir.path, '$bookId.jpg'));
    return copied.path;
  }
}
