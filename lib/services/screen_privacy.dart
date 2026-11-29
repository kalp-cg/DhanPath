import 'package:flutter/services.dart';

/// Hides the app from the recent-apps preview and blocks screen capture
/// (Android FLAG_SECURE). Enabled while App Lock is on.
class ScreenPrivacy {
  static const _channel = MethodChannel('com.dhanpath.tracker/privacy');

  static Future<void> setSecure(bool secure) async {
    try {
      await _channel.invokeMethod('setSecureScreen', secure);
    } on MissingPluginException {
      // Non-Android platforms and tests.
    } on PlatformException {
      // Best effort; never block the caller.
    }
  }
}
