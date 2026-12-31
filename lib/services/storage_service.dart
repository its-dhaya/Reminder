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

  // ---- defaults for new tasks ----
  int get snoozeMinutes => _prefs.getInt('snooze_minutes') ?? 5;

  Future<void> setSnoozeMinutes(int v) => _prefs.setInt('snooze_minutes', v);

  int get defaultRingSeconds => _prefs.getInt('default_ring') ?? 120;

  Future<void> setDefaultRingSeconds(int v) => _prefs.setInt('default_ring', v);

  String? get defaultSoundUri => _prefs.getString('default_sound_uri');

  String? get defaultSoundName => _prefs.getString('default_sound_name');

  Future<void> setDefaultSound(String? uri, String? name) async {
    if (uri == null) {
      await _prefs.remove('default_sound_uri');
      await _prefs.remove('default_sound_name');
    } else {
      await _prefs.setString('default_sound_uri', uri);
      await _prefs.setString('default_sound_name', name ?? 'Custom sound');
    }
  }

  // ---- welcome tour ----
  bool get welcomeDone => _prefs.getBool('welcome_done') ?? false;

  Future<void> setWelcomeDone() => _prefs.setBool('welcome_done', true);

  // ---- backup reminder ----

  /// When a backup file was last saved (milliseconds), or null if never.
  int? get lastBackupAt => _prefs.getInt('last_backup_at');

  Future<void> markBackupDone() =>
      _prefs.setInt('last_backup_at', DateTime.now().millisecondsSinceEpoch);

  /// The backup reminder card stays hidden until this time (milliseconds).
  int get backupNudgeUntil => _prefs.getInt('backup_nudge_until') ?? 0;

  Future<void> setBackupNudgeUntil(int millis) =>
      _prefs.setInt('backup_nudge_until', millis);

  // ---- backup / restore ----

  /// Everything (tasks + daily history) as one JSON string.
  String exportAll() => jsonEncode({
        'app': 'reminder',
        'version': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'lastId': _prefs.getInt(_idKey) ?? 0,
        'tasks': loadTasks().map((t) => t.toJson()).toList(),
        'records': loadRecords().map((k, v) => MapEntry(k, v.toJson())),
        'presets': loadPresets().map((p) => p.toJson()).toList(),
        // Look and defaults, so a new phone feels the same.
        'settings': {
          'theme': themeId,
          'accent': accentColor,
          'haptics': haptics,
          'textScale': textScale,
          'snooze': snoozeMinutes,
          'ring': defaultRingSeconds,
          'soundUri': defaultSoundUri,
          'soundName': defaultSoundName,
        },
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

    // Older backups have no presets; then the current ones are kept.
    final rawPresets = data['presets'];
    final presets = rawPresets is List
        ? rawPresets
            .map((e) => SubtaskPreset.fromJson(e as Map<String, dynamic>))
            .toList()
        : null;

    var lastId = math.max((data['lastId'] as int?) ?? 0, _prefs.getInt(_idKey) ?? 0);
    for (final t in tasks) {
      lastId = math.max(lastId, t.id);
    }

    await saveTasks(tasks);
    await saveRecords(records);
    await saveTimer(null);
    if (presets != null) await savePresets(presets);
    final st = data['settings'];
    if (st is Map<String, dynamic>) {
      if (st['theme'] is String) await setThemeId(st['theme'] as String);
      await setAccentColor(st['accent'] as int?);
      if (st['haptics'] is bool) await setHaptics(st['haptics'] as bool);
      if (st['textScale'] is num) {
        await setTextScale((st['textScale'] as num).toDouble());
      }
      if (st['snooze'] is int) await setSnoozeMinutes(st['snooze'] as int);
      if (st['ring'] is int) await setDefaultRingSeconds(st['ring'] as int);
      await setDefaultSound(
          st['soundUri'] as String?, st['soundName'] as String?);
    }
    await _prefs.setInt(_idKey, lastId);
    return tasks.length;
  }

  static Future<StorageService> open() async =>
      StorageService(await SharedPreferences.getInstance());

  /// Re-reads the stored data. Needed after another isolate (the notification
  /// "Done" button) changed it while the app was in the background.
  Future<void> reload() => _prefs.reload();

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

  // ---- automatic copies (kept on this phone) ----
  static const _snapKey = 'auto_snapshots';
  static const _snapMax = 4;

  bool get autoBackup => _prefs.getBool('auto_backup') ?? true;

  Future<void> setAutoBackup(bool v) => _prefs.setBool('auto_backup', v);

  /// Newest first: {'at': millis, 'tasks': count, 'data': backup JSON}.
  List<Map<String, dynamic>> snapshots() {
    final raw = _prefs.getString(_snapKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Stores a copy of everything now; only the newest few are kept.
  Future<void> addSnapshot() async {
    final list = snapshots();
    list.insert(0, {
      'at': DateTime.now().millisecondsSinceEpoch,
      'tasks': loadTasks().length,
      'data': exportAll(),
    });
    await _prefs.setString(_snapKey, jsonEncode(list.take(_snapMax).toList()));
  }

  /// Called at app start: one automatic copy per week (skipped with no tasks).
  Future<void> maybeAutoSnapshot() async {
    if (!autoBackup || loadTasks().isEmpty) return;
    final list = snapshots();
    final week = const Duration(days: 7).inMilliseconds;
    if (list.isNotEmpty &&
        DateTime.now().millisecondsSinceEpoch - (list.first['at'] as int) < week) {
      return;
    }
    await addSnapshot();
  }

  // ---- start from scratch ----

  /// Deletes every task, all history and presets (settings are kept). An
  /// automatic copy is stored first, so this can still be undone from Settings.
  Future<void> resetAll() async {
    if (loadTasks().isNotEmpty) await addSnapshot();
    await _prefs.remove(_tasksKey);
    await _prefs.remove(_recordsKey);
    await _prefs.remove(_timerKey);
    await _prefs.remove('subtask_presets');
    await _prefs.remove('last_backup_at');
    await _prefs.remove('backup_nudge_until');
    await _prefs.setBool('welcome_done', false);
  }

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
