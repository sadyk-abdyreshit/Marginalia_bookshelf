import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ShareService {
  static const _channel = MethodChannel('marginalia/share');

  /// Opens Android's share window for a PDF. Returns false if it failed.
  Future<bool> sharePdf(String path, String name) async {
    try {
      await _channel.invokeMethod<void>('sharePdf', {
        'path': path,
        'name': name,
      });
      return true;
    } on Exception catch (e) {
      debugPrint('Share failed: $e');
      return false;
    }
  }
}
