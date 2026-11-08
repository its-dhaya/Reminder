import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/active_timer.dart';
import '../models/day_record.dart';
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
      _recordsKey, jsonEncode(records.map((k, v) => MapEntry(k, v.toJson()))));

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
