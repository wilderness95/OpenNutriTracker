import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/extensions.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';

/// Opens the active profile's body measurements.
///
/// A box of its own holding plain numbers, for the same reason as the step
/// counter's: no Hive type id that upstream may later hand out itself.
///
/// Notifies when the records were replaced from outside this feature: a
/// restored backup, or a deletion of all data.
class BodyStore extends ChangeNotifier {
  final HiveDBProvider _db;

  BodyStore(this._db);

  String get activeProfileId => _db.activeProfileId;

  /// The returned [BodyBook] stays with the profile it was opened for.
  Future<BodyBook> open() async => BodyBook(
    await _db.openScopedBox<double>(
      HiveDBProvider.bodyBoxName,
      _db.activeBoxSuffix,
    ),
  );

  Future<void> clear() async {
    await (await open()).clear();
    notifyListeners();
  }

  /// Adds a backup's measurements. Where both have a value for the same day,
  /// the backup's wins, as for the weight log.
  Future<void> restore({
    required Map<BodyPart, double> goals,
    required Map<BodyPart, List<BodyReading>> readings,
  }) async {
    final book = await open();
    for (final MapEntry(:key, :value) in readings.entries) {
      await book.putReadings(key, value);
    }
    for (final MapEntry(:key, :value) in goals.entries) {
      await book.setGoal(key, value);
    }
    notifyListeners();
  }
}

/// One profile's measurements and goals, in centimetres.
class BodyBook {
  static const minCm = 10.0;
  static const maxCm = 300.0;

  static bool isPlausible(double cm) => cm >= minCm && cm <= maxCm;

  static const _readingPrefix = 'cm:';
  static const _goalPrefix = 'goal:';

  final Box<double> _box;

  BodyBook(this._box);

  static String _key(BodyPart part, DateTime day) =>
      '$_readingPrefix${part.name}:${day.toParsedDay()}';

  /// Every reading, oldest first. Parts never measured are left out.
  Map<BodyPart, List<BodyReading>> get readings {
    final all = <BodyPart, List<BodyReading>>{};
    for (final key in _box.keys.cast<String>()) {
      if (!key.startsWith(_readingPrefix)) continue;
      final [_, name, day] = key.split(':');
      final part = BodyPart.byName(name);
      // From a newer version of the app: kept, not shown.
      if (part == null) continue;
      (all[part] ??= []).add((day: DateTime.parse(day), cm: _box.get(key)!));
    }
    for (final list in all.values) {
      list.sort((a, b) => a.day.compareTo(b.day));
    }
    return {
      for (final part in BodyPart.values)
        part: ?all[part],
    };
  }

  Map<BodyPart, double> get goals => {
    for (final part in BodyPart.values)
      part: ?_box.get('$_goalPrefix${part.name}'),
  };

  Future<void> putReadings(BodyPart part, Iterable<BodyReading> readings) =>
      _box.putAll({
        for (final (:day, :cm) in readings) _key(part, day): _tenths(cm),
      });

  Future<void> delete(BodyPart part, DateTime day) =>
      _box.delete(_key(part, day));

  Future<void> setGoal(BodyPart part, double? cm) {
    final key = '$_goalPrefix${part.name}';
    return cm == null ? _box.delete(key) : _box.put(key, _tenths(cm));
  }

  Future<void> clear() => _box.clear();

  /// A tape measure is not read any finer.
  static double _tenths(double cm) => (cm * 10).roundToDouble() / 10;
}
