import 'package:opennutritracker/core/utils/extensions.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';

/// The body measurements and their goals inside a JSON export.
class BodyBackup {
  static const jsonFileName = 'hu_body.json';

  final Map<BodyPart, double> goals;
  final Map<BodyPart, List<BodyReading>> readings;

  const BodyBackup({required this.goals, required this.readings});

  static Future<BodyBackup> read(BodyStore store) async {
    final book = await store.open();
    return BodyBackup(goals: book.goals, readings: book.readings);
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'unit': 'cm',
    'goals': {
      for (final MapEntry(:key, :value) in goals.entries) key.name: value,
    },
    'readings': {
      for (final MapEntry(:key, :value) in readings.entries)
        key.name: {
          for (final (:day, :cm) in value) day.toParsedDay(): cm,
        },
    },
  };

  /// Throws a [FormatException] or [TypeError] on anything [toJson] would not
  /// have written, so a damaged archive is refused before any write. A part
  /// only a newer version knows is skipped.
  factory BodyBackup.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    double cm(Object? value) {
      final number = (value as num).toDouble();
      if (!BodyBook.isPlausible(number)) {
        throw FormatException('Not a body measurement', '$value');
      }
      return number;
    }

    return BodyBackup(
      goals: {
        for (final MapEntry(:key, :value)
            in (map['goals'] as Map<String, dynamic>).entries)
          ?BodyPart.byName(key): cm(value),
      },
      readings: {
        for (final MapEntry(:key, :value)
            in (map['readings'] as Map<String, dynamic>).entries)
          ?BodyPart.byName(key): [
            for (final MapEntry(key: day, value: length)
                in (value as Map<String, dynamic>).entries)
              (day: DateTime.parse(day), cm: cm(length)),
          ],
      },
    );
  }

  Future<void> restore(BodyStore store) =>
      store.restore(goals: goals, readings: readings);
}
