/// A timed step inside a task, e.g. "Plank – 1:00".
class Subtask {
  const Subtask({required this.id, required this.name, required this.seconds});

  final String id;
  final String name;

  /// Default timer length in seconds. 0 = plain checkbox subtask, no timer.
  final int seconds;

  bool get hasTimer => seconds > 0;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'seconds': seconds};

  factory Subtask.fromJson(Map<String, dynamic> j) => Subtask(
        id: j['id'] as String,
        name: j['name'] as String,
        seconds: (j['seconds'] as int?) ?? 0,
      );
}
