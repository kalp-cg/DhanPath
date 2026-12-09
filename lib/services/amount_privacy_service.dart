import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_preferences_service.dart';

class AmountPrivacyService extends ChangeNotifier {
  AmountPrivacyService._();
  static final AmountPrivacyService instance = AmountPrivacyService._();

  static const _prefHideAmounts = 'privacy_hide_amounts';
  static const _prefShakeToHide = 'privacy_shake_to_hide';
  static const _shakeEventChannel = EventChannel(
    'com.dhanpath.tracker/shake_events',
  );

  bool _hideAmounts = false;
  bool _shakeEnabled = false;
  bool _loaded = false;
  StreamSubscription<dynamic>? _shakeSub;

  bool get hideAmounts => _hideAmounts;
  bool get shakeEnabled => _shakeEnabled;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    _hideAmounts = prefs.getBool(_prefHideAmounts) ?? false;
    // Off unless chosen: a phone shaken in a pocket would otherwise hide
    // every amount without the user noticing, and it stays hidden.
    _shakeEnabled = prefs.getBool(_prefShakeToHide) ?? false;
    _syncShakeListener();
    notifyListeners();
  }

  Future<void> setHidden(bool hide) async {
    if (_hideAmounts == hide) return;
    _hideAmounts = hide;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefHideAmounts, hide);
      await WidgetBridge.notifyWidgets();
    } catch (_) {}
  }

  Future<void> toggleHidden() => setHidden(!_hideAmounts);

  Future<void> setShakeEnabled(bool enabled) async {
    if (_shakeEnabled == enabled) return;
    _shakeEnabled = enabled;
    _syncShakeListener();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefShakeToHide, enabled);
    } catch (_) {}
  }

  void _syncShakeListener() {
    _shakeSub?.cancel();
    _shakeSub = null;
    if (!_shakeEnabled) return;
    try {
      _shakeSub = _shakeEventChannel.receiveBroadcastStream().listen(
        (event) {
          if (event == true) {
            toggleHidden();
          }
        },
        onError: (_) {},
      );
    } catch (_) {
      // Non-Android / unit tests safely ignore missing EventChannel
    }
  }

  String maskText(String plainValue, {String replacement = '₹••••'}) {
    return _hideAmounts ? replacement : plainValue;
  }
}
