import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'cover_service.dart';
import 'pdf_scanner.dart';
import 'storage_access.dart';

class PhonePdfLibrary extends ChangeNotifier with WidgetsBindingObserver {
  PhonePdfLibrary._();

  static final PhonePdfLibrary instance = PhonePdfLibrary._();

  final PdfScanner _scanner = PdfScanner();
  final StorageAccess _storage = StorageAccess();
  final CoverService _covers = CoverService();

  bool hasAccess = false;
  bool scanning = false;
  bool scanDone = false;
  List<File> files = const <File>[];
  Map<String, String> covers = const <String, String>{};

  bool _started = false;
  bool _rendering = false;

  /// Call once when the app starts.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    await refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may have just turned the permission on in Android settings.
    if (state == AppLifecycleState.resumed) refresh();
  }

  /// Checks the permission, and scans if scanning is switched on.
  Future<void> refresh() async {
    final allowed = await _storage.hasAllFilesAccess();
    if (allowed != hasAccess) {
      hasAccess = allowed;
      notifyListeners();
    }
    if (AppSettings.instance.scanPhonePdfs &&
        hasAccess &&
        !scanDone &&
        !scanning) {
      await scan();
    }
  }

  Future<void> requestAccess() => _storage.requestAllFilesAccess();

  Future<void> scan() async {
    if (scanning) return;
    scanning = true;
    notifyListeners();

    try {
      final found = await _scanner.scan();

      // Reuse covers made in earlier runs.
      final existing = <String, String>{};
      for (final file in found) {
        final id = scannedBookId(file.path);
        final cover = await _covers.existingPdfCover(id);
        if (cover != null) existing[id] = cover;
      }

      files = found;
      covers = existing;
      scanDone = true;
    } catch (e, st) {
      debugPrint('Scan failed: $e\n$st');
    } finally {
      scanning = false;
      notifyListeners();
    }

    unawaited(_renderMissingCovers());
  }

  /// Makes covers one at a time with short pauses, so the screen stays smooth.
  Future<void> _renderMissingCovers() async {
    if (_rendering) return;
    _rendering = true;
    try {
      for (final file in List<File>.of(files)) {
        if (!AppSettings.instance.scanPhonePdfs) break;
        final id = scannedBookId(file.path);
        if (covers.containsKey(id)) continue;

        final cover = await _covers.renderPdfCover(id, file.path);
        if (cover == null) continue;

        covers = {...covers, id: cover};
        notifyListeners();
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    } finally {
      _rendering = false;
    }
  }
}
