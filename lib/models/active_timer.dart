/// The one subtask timer that is currently running (stored so it survives restarts).
class ActiveTimer {
  const ActiveTimer({
    required this.taskId,
    required this.subtaskId,
    required this.endsAt,
  });

  final int taskId;
  final String subtaskId;
  final DateTime endsAt;

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'subtaskId': subtaskId,
        'endsAt': endsAt.toIso8601String(),
      };

  factory ActiveTimer.fromJson(Map<String, dynamic> j) => ActiveTimer(
        taskId: j['taskId'] as int,
        subtaskId: j['subtaskId'] as String,
        endsAt: DateTime.parse(j['endsAt'] as String),
      );
}
