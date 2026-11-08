import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/alarm_service.dart';
import '../services/storage_service.dart';

/// Both are created in main() and injected through ProviderScope overrides.
final storageProvider = Provider<StorageService>(
  (ref) => throw UnimplementedError('storageProvider must be overridden'),
);

final alarmServiceProvider = Provider<AlarmService>(
  (ref) => throw UnimplementedError('alarmServiceProvider must be overridden'),
);
