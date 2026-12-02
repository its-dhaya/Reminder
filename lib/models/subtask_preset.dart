import 'subtask.dart';

/// A saved list of subtasks that can be added to any task ("Morning workout").
class SubtaskPreset {
  const SubtaskPreset({required this.name, required this.subtasks});

  final String name;
  final List<Subtask> subtasks;

  Map<String, dynamic> toJson() =>
      {'name': name, 'subtasks': subtasks.map((s) => s.toJson()).toList()};

  factory SubtaskPreset.fromJson(Map<String, dynamic> j) => SubtaskPreset(
        name: j['name'] as String,
        subtasks: (j['subtasks'] as List)
            .map((e) => Subtask.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
