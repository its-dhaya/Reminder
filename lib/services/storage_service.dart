import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/active_timer.dart';
import '../models/day_record.dart';
import '../models/subtask_preset.dart';
import '../models/task.dart';

/// Everything is stored on the device as JSON in SharedPreferences.
class StorageService {
  StorageService(this._prefs);

  final SharedPreferences _prefs;

  static const _tasksKey = 'tasks';
  static const _recordsKey = 'records';
  static const _timerKey = 'active_timer';
  static const _idKey = 'last_task_id';
  static const _schemaKey = 'alarm_schema';

  /// Bumped whenever the way alarms are scheduled changes, so old alarms get rebuilt once.
  int get alarmSchema => _prefs.getInt(_schemaKey) ?? 0;

  Future<void> setAlarmSchema(int value) => _prefs.setInt(_schemaKey, value);

  // ---- settings ----
  String? get themeId => _prefs.getString('theme');

  Future<void> setThemeId(String id) => _prefs.setString('theme', id);

  /// Custom accent colour (ARGB int). null = use the theme's own accent.
  int? get accentColor => _prefs.getInt('accent_color');

  Future<void> setAccentColor(int? value) => value == null
      ? _prefs.remove('accent_color')
      : _prefs.setInt('accent_color', value);

  bool get haptics => _prefs.getBool('haptics') ?? true;

  Future<void> setHaptics(bool value) => _prefs.setBool('haptics', value);

  /// Text size multiplier (0.9 small, 1.0 normal, 1.15 large).
  double get textScale => _prefs.getDouble('text_scale') ?? 1.0;

  Future<void> setTextScale(double value) => _prefs.setDouble('text_scale', value);

  bool get batteryPromptShown => _prefs.getBool('battery_prompt_shown') ?? false;

  Future<void> setBatteryPromptShown(bool value) =>
      _prefs.setBool('battery_prompt_shown', value);

  // ---- backup / restore ----

  /// Everything (tasks + daily history) as one JSON string.
  String exportAll() => jsonEncode({
        'app': 'reminder',
        'version': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'lastId': _prefs.getInt(_idKey) ?? 0,
        'tasks': loadTasks().map((t) => t.toJson()).toList(),
        'records': loadRecords().map((k, v) => MapEntry(k, v.toJson())),
      });

  /// Replaces all tasks and history with a backup. Throws if the text is not a
  /// valid backup, before anything is changed. Returns the number of tasks.
  Future<int> importAll(String raw) async {
    final data = jsonDecode(raw);
    if (data is! Map<String, dynamic> || data['app'] != 'reminder') {
      throw const FormatException('Not a Reminder backup');
    }
    final tasks = (data['tasks'] as List)
        .map((e) => Task.fromJson(e as Map<String, dynamic>))
        .toList();
    final records = (data['records'] as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, DayRecord.fromJson(v as Map<String, dynamic>)));

    var lastId = math.max((data['lastId'] as int?) ?? 0, _prefs.getInt(_idKey) ?? 0);
    for (final t in tasks) {
      lastId = math.max(lastId, t.id);
    }

    await saveTasks(tasks);
    await saveRecords(records);
    await saveTimer(null);
    await _prefs.setInt(_idKey, lastId);
    return tasks.length;
  }

  static Future<StorageService> open() async =>
      StorageService(await SharedPreferences.getInstance());

  // ---- tasks ----
  List<Task> loadTasks() {
    final raw = _prefs.getString(_tasksKey);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => Task.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveTasks(List<Task> tasks) => _prefs.setString(
      _tasksKey, jsonEncode(tasks.map((t) => t.toJson()).toList()));

  // ---- subtask presets ----
  List<SubtaskPreset> loadPresets() {
    final raw = _prefs.getString('subtask_presets');
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => SubtaskPreset.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> savePresets(List<SubtaskPreset> presets) => _prefs.setString(
      'subtask_presets', jsonEncode(presets.map((p) => p.toJson()).toList()));

  /// Small incrementing ids keep notification ids inside the 32-bit range.
  Future<int> nextId() async {
    final id = (_prefs.getInt(_idKey) ?? 0) + 1;
    await _prefs.setInt(_idKey, id);
    return id;
  }

  // ---- daily completion records ----
  Map<String, DayRecord> loadRecords() {
    final raw = _prefs.getString(_recordsKey);
    if (raw == null) return {};
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return map.map(
        (k, v) => MapEntry(k, DayRecord.fromJson(v as Map<String, dynamic>)));
  }

  Future<void> saveRecords(Map<String, DayRecord> records) => _prefs.setString(
      _recordsKey,
      jsonEncode(records.map((k, v) => MapEntry(k, v.toJson()))));

  // ---- running subtask timer ----
  ActiveTimer? loadTimer() {
    final raw = _prefs.getString(_timerKey);
    if (raw == null) return null;
    return ActiveTimer.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveTimer(ActiveTimer? timer) => timer == null
      ? _prefs.remove(_timerKey)
      : _prefs.setString(_timerKey, jsonEncode(timer.toJson()));
}
