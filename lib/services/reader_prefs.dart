import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum ReaderColorMode { day, night, sepia }

/// How far a flick carries the pages in vertical mode.
enum ReaderScrollSpeed { normal, fast, veryFast }

extension ReaderScrollSpeedValue on ReaderScrollSpeed {
  /// pdfrx's friction setting. A larger value means the page keeps moving
  /// longer after a flick. The default (normal) is pdfrx's own value.
  double get friction => switch (this) {
    ReaderScrollSpeed.normal => 0.0000135,
    ReaderScrollSpeed.fast => 0.01,
    ReaderScrollSpeed.veryFast => 0.1,
  };
}

/// Reading settings for one PDF.
class ReaderPrefs {
  final bool horizontal;
  final ReaderColorMode colorMode;
  final ReaderScrollSpeed scrollSpeed;

  const ReaderPrefs({
    this.horizontal = false,
    this.colorMode = ReaderColorMode.day,
    this.scrollSpeed = ReaderScrollSpeed.normal,
  });

  ReaderPrefs copyWith({
    bool? horizontal,
    ReaderColorMode? colorMode,
    ReaderScrollSpeed? scrollSpeed,
  }) => ReaderPrefs(
    horizontal: horizontal ?? this.horizontal,
    colorMode: colorMode ?? this.colorMode,
    scrollSpeed: scrollSpeed ?? this.scrollSpeed,
  );
}

/// Saves the reading settings of every book in one small file.
class ReaderPrefsStore {
  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'marginalia_reader.json'));
  }

  Future<Map<String, dynamic>> _readAll() async {
    try {
      final file = await _file();
      if (!await file.exists()) return {};
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('Reader settings load failed: $e');
      return {};
    }
  }

  Future<ReaderPrefs> load(String bookId) async {
    final data = (await _readAll())[bookId];
    if (data is! Map) return const ReaderPrefs();
    return ReaderPrefs(
      horizontal: data['horizontal'] == true,
      colorMode:
          ReaderColorMode.values.asNameMap()[data['colorMode']] ??
          ReaderColorMode.day,
      scrollSpeed:
          ReaderScrollSpeed.values.asNameMap()[data['scrollSpeed']] ??
          ReaderScrollSpeed.normal,
    );
  }

  Future<void> save(String bookId, ReaderPrefs prefs) async {
    try {
      final all = await _readAll();
      all[bookId] = {
        'horizontal': prefs.horizontal,
        'colorMode': prefs.colorMode.name,
        'scrollSpeed': prefs.scrollSpeed.name,
      };
      await (await _file()).writeAsString(jsonEncode(all));
    } catch (e) {
      debugPrint('Reader settings save failed: $e');
    }
  }
}
