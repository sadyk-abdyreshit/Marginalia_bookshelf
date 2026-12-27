import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ScreenService {
  static const _channel = MethodChannel('marginalia/screen');

  /// The phone's current brightness, from 0.05 to 1.0.
  Future<double> getSystemBrightness() async {
    try {
      final value = await _channel.invokeMethod<double>('getSystemBrightness');
      return (value ?? 0.5).clamp(0.05, 1.0).toDouble();
    } on Exception catch (e) {
      debugPrint('Brightness read failed: $e');
      return 0.5;
    }
  }

  /// Sets the brightness for this app only. Pass null to go back to the
  /// phone's own setting.
  Future<void> setWindowBrightness(double? value) async {
    try {
      await _channel.invokeMethod<void>('setWindowBrightness', {
        'value': value ?? -1.0,
      });
    } on Exception catch (e) {
      debugPrint('Brightness change failed: $e');
    }
  }
}
