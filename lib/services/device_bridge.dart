import 'package:flutter/services.dart';

/// Small helpers that live in MainActivity.kt (channel "reminder/ringtone").
class DeviceBridge {
  static const _channel = MethodChannel('reminder/ringtone');

  /// True when Android may delay or kill the app's alarms to save battery.
  static Future<bool> isBatteryRestricted() async {
    try {
      return await _channel.invokeMethod<bool>('batteryRestricted') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> openBatterySettings() => _call('openBatterySettings');

  static Future<void> openFullScreenSettings() =>
      _call('openFullScreenSettings');

  /// Sends the app to the background (used after Done / Snooze in the notification).
  static Future<void> moveToBack() => _call('toBack');

  /// Lets the user pick where to save [content]. false = cancelled.
  static Future<bool> saveFile(String name, String content) async {
    final ok = await _channel
        .invokeMethod<bool>('saveFile', {'name': name, 'content': content});
    return ok ?? false;
  }

  /// Lets the user pick a file and returns its text, or null if cancelled.
  static Future<String?> openFile() =>
      _channel.invokeMethod<String>('openFile');

  static Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on PlatformException {
      // ignore
    } on MissingPluginException {
      // ignore
    }
  }
}
