import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class StorageAccess {
  static const _channel = MethodChannel('marginalia/storage');

  /// True when the app is allowed to read all files on the phone.
  Future<bool> hasAllFilesAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasAllFilesAccess') ?? false;
    } on Exception catch (e) {
      debugPrint('Storage check failed: $e');
      return false;
    }
  }

  /// Opens the settings page where the user turns the permission on.
  Future<void> requestAllFilesAccess() async {
    try {
      await _channel.invokeMethod('requestAllFilesAccess');
    } on Exception catch (e) {
      debugPrint('Storage request failed: $e');
    }
  }
}
