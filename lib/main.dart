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

  // The container is created up front so notification buttons (Done / Snooze)
  // can use the same providers as the screens.
  final container = ProviderContainer(
    overrides: [
      storageProvider.overrideWithValue(storage),
      alarmServiceProvider.overrideWithValue(alarms),
    ],
  );

  await alarms.init(
    onResponse: (payload, actionId) =>
        handleNotification(container, payload, actionId),
  );

  // Once after an update: drop old alarms and rebuild them with the current scheme.
  const alarmSchema = 2;
  if (storage.alarmSchema < alarmSchema) {
    await alarms.rebuildAll(storage.loadTasks());
    await storage.setAlarmSchema(alarmSchema);
  }

  // Keep the next monthly / yearly events scheduled.
  await alarms.refreshDated(storage.loadTasks());

  // If an alarm started the app (e.g. from the lock screen), handle it first.
  final launch = await alarms.launchResponse();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ReminderApp(),
    ),
  );

  if (launch != null) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => handleNotification(container, launch.payload, launch.actionId),
    );
  }
}
