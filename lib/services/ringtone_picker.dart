import 'package:flutter/services.dart';

/// A chosen alarm sound: an Android content URI plus a display name.
class SoundChoice {
  const SoundChoice(this.uri, this.name);

  final String uri;
  final String name;
}

/// Native alarm sound (RingAlarm.kt). A native alarm is registered next to every
/// notification; when it fires, a foreground service loops the sound for the
/// task's ring duration, whether or not the app or the alarm page is open.
class AlarmSound {
  static const _channel = MethodChannel('reminder/ringtone');

  /// [uri] null = the phone's default alarm sound. [repeatMs] > 0 re-arms itself
  /// after ringing (24 h for daily, 7 days for weekly).
  static Future<void> schedule({
    required int id,
    required int atMillis,
    String? uri,
    required int seconds,
    int repeatMs = 0,
  }) =>
      _call('scheduleRing', {
        'id': id,
        'at': atMillis,
        'uri': uri,
        'seconds': seconds,
        'repeat': repeatMs,
      });

  static Future<void> cancel(int id) => _call('cancelRing', {'id': id});

  /// Silences a ringing alarm.
  static Future<void> stop() => _call('stop', null);

  static Future<void> _call(String method, Map<String, dynamic>? args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on PlatformException {
      // The notification still shows; only the sound is affected.
    } on MissingPluginException {
      // Native side not installed yet (e.g. hot restart after a Kotlin change).
    }
  }
}

/// Picks a sound through MainActivity.kt (channel "reminder/ringtone").
class RingtonePicker {
  static const _channel = MethodChannel('reminder/ringtone');

  /// Android's own ringtone / alarm sound list.
  static Future<SoundChoice?> pickSystem({String? current}) =>
      _pick('pickSystem', {'current': current});

  /// Any audio file on the phone. It is copied into the Alarms folder so it
  /// keeps working even if the original file is moved.
  static Future<SoundChoice?> pickFile() => _pick('pickFile', null);

  static Future<SoundChoice?> _pick(
      String method, Map<String, dynamic>? args) async {
    final result = await _channel.invokeMapMethod<String, String>(method, args);
    final uri = result?['uri'];
    if (result == null || uri == null) return null; // user cancelled
    return SoundChoice(uri, result['name'] ?? 'Custom sound');
  }
}
