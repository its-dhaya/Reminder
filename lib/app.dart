import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'screens/alarm/alarm_screen.dart';
import 'screens/splash/splash_gate.dart';
import 'screens/task_detail/task_detail_screen.dart';

final navigatorKey = GlobalKey<NavigatorState>();

String? _lastPayload;
DateTime _lastPayloadAt = DateTime.fromMillisecondsSinceEpoch(0);

/// Opens the right page for a tapped / full-screen alarm notification.
///   'alarm:<taskId>'            -> alarm page
///   'timer:<taskId>:<subtaskId>' -> task detail
void openPayload(String payload) {
  // The same alarm can be reported twice (launch details + tap callback).
  final now = DateTime.now();
  if (payload == _lastPayload && now.difference(_lastPayloadAt).inSeconds < 3) {
    return;
  }
  _lastPayload = payload;
  _lastPayloadAt = now;

  final parts = payload.split(':');
  final taskId = parts.length > 1 ? int.tryParse(parts[1]) : null;
  final nav = navigatorKey.currentState;
  if (taskId == null || nav == null) return;

  if (parts[0] == 'alarm') {
    nav.push(MaterialPageRoute(builder: (_) => AlarmScreen(taskId: taskId)));
  } else if (parts[0] == 'timer') {
    nav.push(
        MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: taskId)));
  }
}

class ReminderApp extends StatelessWidget {
  const ReminderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Reminder',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: buildTheme(),
      home: const SplashGate(),
    );
  }
}
