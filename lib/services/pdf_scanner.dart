import 'dart:io';

import 'package:path/path.dart' as p;

const _scanIdPrefix = 'file_';

/// A stable id for a PDF found on the phone. It is built from the file's
/// path, so the same file always gets the same id, even after a restart.
String scannedBookId(String path) =>
    '$_scanIdPrefix${_stableHash(path).toRadixString(16)}';

bool isScannedId(String id) => id.startsWith(_scanIdPrefix);

int _stableHash(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

class PdfScanner {
  static const _roots = ['/storage/emulated/0'];

  /// Finds every .pdf file in the phone's main storage.
  Future<List<File>> scan() async {
    final found = <File>[];
    for (final root in _roots) {
      final dir = Directory(root);
      if (await dir.exists()) {
        await _walk(dir, found);
      }
    }
    found.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    return found;
  }

  Future<void> _walk(Directory dir, List<File> found) async {
    List<FileSystemEntity> entries = const [];
    try {
      entries = await dir.list(followLinks: false).toList();
    } catch (_) {
      return; // this folder cannot be read, so skip it
    }

    for (final entry in entries) {
      final name = p.basename(entry.path);
      if (name.startsWith('.')) continue; // hidden folders and files

      if (entry is Directory) {
        if (name == 'Android') continue; // other apps' private data
        await _walk(entry, found);
      } else if (entry is File && name.toLowerCase().endsWith('.pdf')) {
        found.add(entry);
      }
    }
  }
}
