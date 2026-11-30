import 'package:flutter/services.dart';

/// Light vibration feedback. Can be switched off in Settings.
class Haptics {
  static bool enabled = true;

  /// Small tick: switching tabs, picking a day.
  static void tap() {
    if (enabled) HapticFeedback.selectionClick();
  }

  /// Slightly stronger: completing or missing a task.
  static void confirm() {
    if (enabled) HapticFeedback.lightImpact();
  }
}
