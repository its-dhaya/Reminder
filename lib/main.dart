import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'providers/records_provider.dart';
import 'providers/services_provider.dart';
import 'services/alarm_service.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = await StorageService.open();
  final alarms = AlarmService()..snoozeMinutes = storage.snoozeMinutes;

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
  const alarmSchema = 3;
  if (storage.alarmSchema < alarmSchema) {
    await alarms.rebuildAll(storage.loadTasks());
    await storage.setAlarmSchema(alarmSchema);
  }

  // Keep the next monthly / yearly events scheduled.
  await alarms.refreshDated(storage.loadTasks());

  // One automatic copy of everything per week (kept on the phone).
  await storage.maybeAutoSnapshot();

  // If an alarm started the app (e.g. from the lock screen), handle it first.
  final launch = await alarms.launchResponse();

  // "Done" from the notification runs in a separate isolate; when the app comes
  // back to the front, reload what it saved.
  WidgetsBinding.instance
      .addObserver(_ResumeSync(storage, () => container.invalidate(recordsProvider)));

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

class _ResumeSync with WidgetsBindingObserver {
  _ResumeSync(this._storage, this._onReloaded);

  final StorageService _storage;
  final VoidCallback _onReloaded;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _storage.reload().then((_) => _onReloaded());
    }
  }
}
