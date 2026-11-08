import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'providers/services_provider.dart';
import 'services/alarm_service.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = await StorageService.open();
  final alarms = AlarmService();
  await alarms.init(onPayload: openPayload);

  // Once after an update: drop old alarms and rebuild them with the current scheme.
  const alarmSchema = 2;
  if (storage.alarmSchema < alarmSchema) {
    await alarms.rebuildAll(storage.loadTasks());
    await storage.setAlarmSchema(alarmSchema);
  }

  // If an alarm started the app (e.g. from the lock screen), open its page first.
  final launchPayload = await alarms.launchPayload();

  runApp(
    ProviderScope(
      overrides: [
        storageProvider.overrideWithValue(storage),
        alarmServiceProvider.overrideWithValue(alarms),
      ],
      child: const ReminderApp(),
    ),
  );

  if (launchPayload != null) {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => openPayload(launchPayload));
  }
}
