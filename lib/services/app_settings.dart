import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../l10n/app_strings.dart';

class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  ThemeMode themeMode = ThemeMode.system;
  String wallpaperId = 'tropical';
  String languageCode = _deviceLanguage();
  bool scanPhonePdfs = true;

  static String _deviceLanguage() {
    final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    return AppStrings.languageNames.containsKey(code) ? code : 'en';
  }

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'marginalia_settings.json'));
  }

  Future<void> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;

      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      themeMode = ThemeMode.values.asNameMap()[data['themeMode']] ?? themeMode;

      final wallpaper = data['wallpaperId'];
      if (wallpaper is String) wallpaperId = wallpaper;

      final language = data['languageCode'];
      if (language is String &&
          AppStrings.languageNames.containsKey(language)) {
        languageCode = language;
      }

      final scan = data['scanPhonePdfs'];
      if (scan is bool) scanPhonePdfs = scan;

      notifyListeners();
    } catch (e) {
      debugPrint('Settings load failed: $e');
    }
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      await file.writeAsString(
        jsonEncode({
          'themeMode': themeMode.name,
          'wallpaperId': wallpaperId,
          'languageCode': languageCode,
          'scanPhonePdfs': scanPhonePdfs,
        }),
      );
    } catch (e) {
      debugPrint('Settings save failed: $e');
    }
  }

  void setThemeMode(ThemeMode value) {
    themeMode = value;
    notifyListeners();
    _save();
  }

  void setWallpaper(String id) {
    wallpaperId = id;
    notifyListeners();
    _save();
  }

  void setLanguage(String code) {
    languageCode = code;
    notifyListeners();
    _save();
  }

  void setScanPhonePdfs(bool value) {
    scanPhonePdfs = value;
    notifyListeners();
    _save();
  }
}
