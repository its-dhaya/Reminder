import 'package:flutter/material.dart';

import '../models/task.dart';

/// Icons a task can wear. The key is what gets stored in the task.
const taskIcons = <String, IconData>{
  'task': Icons.task_alt,
  'book': Icons.menu_book,
  'study': Icons.school_outlined,
  'code': Icons.code,
  'work': Icons.work_outline,
  'fitness': Icons.fitness_center,
  'run': Icons.directions_run,
  'bike': Icons.pedal_bike,
  'meditate': Icons.self_improvement,
  'water': Icons.water_drop_outlined,
  'pill': Icons.medication_outlined,
  'sleep': Icons.bedtime_outlined,
  'food': Icons.restaurant,
  'clean': Icons.cleaning_services_outlined,
  'money': Icons.savings_outlined,
  'cart': Icons.shopping_cart_outlined,
  'call': Icons.call_outlined,
  'music': Icons.music_note,
  'pet': Icons.pets,
  'plant': Icons.local_florist_outlined,
};

/// The icon chosen for [t], or null when none was picked.
IconData? pickedIconOf(Task t) => t.icon == null ? null : taskIcons[t.icon];

/// The chosen icon, or a sensible default.
IconData iconOfTask(Task t) =>
    pickedIconOf(t) ?? (t.hasSubtasks ? Icons.checklist : Icons.task_alt);
