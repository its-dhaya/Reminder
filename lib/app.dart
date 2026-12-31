import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'models/day_record.dart';
import 'models/task.dart';
import 'providers/records_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/services_provider.dart';
import 'providers/task_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/alarm/alarm_screen.dart';
import 'screens/splash/splash_gate.dart';
import 'screens/task_detail/task_detail_screen.dart';
import 'services/device_bridge.dart';
import 'services/ringtone_picker.dart';

final navigatorKey = GlobalKey<NavigatorState>();

String? _lastKey;
DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

int? _taskIdOf(String payload) {
  final parts = payload.split(':');
  return parts.length > 1 ? int.tryParse(parts[1]) : null;
}

/// Entry point for every notification tap / button.
///   plain tap on 'alarm:<taskId>'     -> alarm page
///   plain tap on 'timer:<taskId>:...' -> task detail
///   'Done' / 'Snooze 5 min' buttons   -> handled right here, then back to background
void handleNotification(ProviderContainer container, String payload, String? actionId) {
  // The same event can be reported twice (launch details + tap callback).
  final key = '$payload|$actionId';
  final now = DateTime.now();
  if (key == _lastKey && now.difference(_lastAt).inSeconds < 3) return;
  _lastKey = key;
  _lastAt = now;

  if (actionId == 'done' || actionId == 'snooze') {
    _quickAction(container, payload, actionId!);
  } else {
    openPayload(payload);
  }
}

Future<void> _quickAction(
    ProviderContainer container, String payload, String action) async {
  final taskId = _taskIdOf(payload);
  final task = taskId == null ? null : taskById(container.read(tasksProvider), taskId);
  if (task == null) return;

  final alarms = container.read(alarmServiceProvider);
  await AlarmSound.stop();
  await alarms.dismiss(task);

  if (action == 'snooze') {
    await alarms.snooze(task, alarms.snoozeMinutes);
  } else {
    final record = container
            .read(recordsProvider)[recordKey(task.id, DateTime.now())] ??
        const DayRecord();
    if (task.allSubtasksDone(record)) {
      await container.read(recordsProvider.notifier).setDone(task, true);
    } else {
      // Subtasks are still open: show the checklist instead of completing.
      _push(TaskDetailScreen(taskId: task.id), 'detail:${task.id}');
      return;
    }
  }
  await DeviceBridge.moveToBack();
}

void openPayload(String payload) {
  final taskId = _taskIdOf(payload);
  if (taskId == null) return;
  if (payload.startsWith('alarm:')) {
    _push(AlarmScreen(taskId: taskId), 'alarm:$taskId');
  } else if (payload.startsWith('timer:') || payload.startsWith('headsup:')) {
    _push(TaskDetailScreen(taskId: taskId), 'detail:$taskId');
  }
}

/// Opens a page coming from a notification. The stack is reset to
/// Home -> [page], so one Back always returns to Home (before, every alarm,
/// timer or Done tap piled another page on top). If that same page is already
/// showing, nothing happens.
void _push(Widget page, String name) {
  final nav = navigatorKey.currentState;
  if (nav == null) return;
  String? topName;
  nav.popUntil((r) {
    topName = r.settings.name;
    return true; // only peeks at the top route, never pops
  });
  if (topName == name) return;
  nav.pushAndRemoveUntil(
    MaterialPageRoute(settings: RouteSettings(name: name), builder: (_) => page),
    (r) => r.isFirst,
  );
}

class ReminderApp extends ConsumerWidget {
  const ReminderApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final mode = ref.watch(themeProvider);
    // Your accent colour (if any) applies to both the light and the dark look.
    // Black and white only: the accent picker is gone, so palettes are used as is.
    AppPalette tinted(AppPalette p) => p;
    return MaterialApp(
      title: 'Reminder',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: buildTheme(tinted(lightPalette)),
      darkTheme: buildTheme(tinted(darkPalette)),
      themeMode: themeModeOf(mode),
      // Text size setting, on top of the phone's own font size.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(mq.textScaler.scale(1) * settings.textScale),
          ),
          child: child!,
        );
      },
      home: const SplashGate(),
    );
  }
}
