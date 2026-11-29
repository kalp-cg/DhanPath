import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class GeneralVoiceService {
  static const MethodChannel _channel = MethodChannel(
    'com.dhanpath.tracker/general_voice',
  );
  static final GeneralVoiceService _instance = GeneralVoiceService._internal();

  factory GeneralVoiceService() => _instance;
  GeneralVoiceService._internal();

  void Function(String? initialQuery)? onWakeWordTriggered;

  void init({void Function(String? initialQuery)? onTriggered}) {
    onWakeWordTriggered = onTriggered;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWakeWordDetected') {
        String? initialQuery;
        if (call.arguments is Map) {
          initialQuery = (call.arguments as Map)['initialQuery'] as String?;
        }
        onWakeWordTriggered?.call(initialQuery);
      }
    });
  }

  Future<String?> checkInitialTrigger() async {
    try {
      final res = await _channel.invokeMethod<Map>('getInitialVoiceTrigger');
      if (res != null && res['trigger'] == true) {
        return (res['initialQuery'] as String?) ?? '';
      }
    } catch (e) {
      debugPrint('Error checking initial voice trigger: $e');
    }
    return null;
  }

  Future<bool> startService() async {
    try {
      final res = await _channel.invokeMethod<bool>('startGeneralService');
      final started = res ?? false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('general_voice_enabled', started);
      return started;
    } catch (e) {
      debugPrint('Error starting General Voice service: $e');
      return false;
    }
  }

  Future<bool> stopService() async {
    try {
      final res = await _channel.invokeMethod<bool>('stopGeneralService');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('general_voice_enabled', false);
      return res ?? false;
    } catch (e) {
      debugPrint('Error stopping General Voice service: $e');
      return false;
    }
  }

  Future<bool> isRunning() async {
    try {
      final res = await _channel.invokeMethod<bool>('isGeneralServiceRunning');
      return res ?? false;
    } catch (e) {
      return false;
    }
  }

  Future<void> testTrigger({String query = ''}) async {
    try {
      await _channel.invokeMethod('testTriggerWakeWord');
    } catch (e) {
      debugPrint('Error triggering test wake-word: $e');
    }
  }

  /// Speaks greeting via native on-device TTS: "What did you spend?"
  Future<void> speakGreeting({String? message}) async {
    try {
      final text = message ?? "What did you spend?";
      await _channel.invokeMethod('speakAssistantGreeting', {'message': text});
    } catch (e) {
      debugPrint('TTS greeting error: $e');
    }
  }

  /// Speaks [message] with the phone's on-device voice for [languageTag]
  /// (e.g. "gu-IN") and completes when it finishes. Returns false when this
  /// phone has no voice for the language; callers then show text only.
  Future<bool> speak(String message, String languageTag) async {
    // Some engines never report completion; never block the mic forever.
    final limit = Duration(milliseconds: 3000 + message.length * 110);
    try {
      final ok = await _channel
          .invokeMethod<bool>('speak', {'message': message, 'language': languageTag})
          .timeout(limit, onTimeout: () => true);
      return ok ?? false;
    } catch (e) {
      debugPrint('TTS speak error: $e');
      return false;
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _channel.invokeMethod('stopSpeaking');
    } catch (_) {}
  }

  Future<String> getAssistantName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('assistant_wake_name') ?? 'General';
  }

  Future<void> setAssistantName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('assistant_wake_name', name.trim());
  }

  Future<bool> isGreetingAudioEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('assistant_audio_greeting_enabled') ?? true;
  }

  Future<void> setGreetingAudioEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('assistant_audio_greeting_enabled', enabled);
  }
}
