import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';

/// The step history and goal inside a JSON export.
///
/// Whether sync is on is left out: on another phone the permission it needs
/// has not been granted yet.
class StepsBackup {
  static const jsonFileName = 'hu_steps.json';

  final int goal;
  final Map<DateTime, int> days;

  const StepsBackup({required this.goal, required this.days});

  static Future<StepsBackup> read(StepsStore store) async {
    final book = await store.open();
    return StepsBackup(goal: book.goal, days: book.days);
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'goal': goal,
    'days': {
      for (final MapEntry(:key, :value) in days.entries) dayKey(key): value,
    },
  };

  /// Throws a [FormatException] or [TypeError] on anything [toJson] would not
  /// have written, so a damaged archive is refused before any write.
  factory StepsBackup.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    final days = (map['days'] as Map<String, dynamic>).map((key, value) {
      final day = DateTime.parse(key);
      final steps = value as int;
      if (steps < 0) throw FormatException('Negative step count', key);
      return MapEntry(DateTime(day.year, day.month, day.day), steps);
    });
    return StepsBackup(goal: map['goal'] as int, days: days);
  }

  Future<void> restore(StepsStore store) =>
      store.restore(goal: goal, days: days);
}
