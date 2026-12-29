import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';

/// Opens the active profile's step records.
///
/// A box of its own holding plain numbers, so this fork needs no Hive type id
/// or `ConfigDBO` field number that upstream may later hand out itself.
///
/// Notifies when the records were replaced from outside the step feature: a
/// restored backup, or a deletion of all data.
class StepsStore extends ChangeNotifier {
  final HiveDBProvider _db;

  StepsStore(this._db);

  String get activeProfileId => _db.activeProfileId;

  /// The returned [StepsBook] stays with the profile it was opened for, so a
  /// profile switch during a sync cannot send one person's steps to another.
  Future<StepsBook> open() async => StepsBook(
    await _db.openScopedBox<int>(
      HiveDBProvider.stepsBoxName,
      _db.activeBoxSuffix,
    ),
  );

  Future<void> clear() async {
    await (await open()).clear();
    notifyListeners();
  }

  /// Adds the [days] this phone does not know yet; its own totals stay.
  Future<void> restore({
    required int goal,
    required Map<DateTime, int> days,
  }) async {
    final book = await open();
    final known = book.days;
    await book.setGoal(goal);
    await book.putDays({
      for (final MapEntry(:key, :value) in days.entries)
        if (!known.containsKey(key)) key: value,
    });
    notifyListeners();
  }
}

/// One profile's daily step totals and step settings.
class StepsBook {
  static const defaultGoal = 8000;
  static const minGoal = 1000;
  static const maxGoal = 50000;

  static const _enabledKey = 'enabled';
  static const _goalKey = 'goal';
  static const _creditSinceKey = 'creditSince';
  static const _lastSyncKey = 'lastSync';
  static const _dayPrefix = 'day:';
  static const _creditPrefix = 'credit:';

  final Box<int> _box;

  StepsBook(this._box);

  bool get enabled => _box.get(_enabledKey) == 1;

  Future<void> setEnabled(bool value) => _box.put(_enabledKey, value ? 1 : 0);

  int get goal => _box.get(_goalKey) ?? defaultGoal;

  Future<void> setGoal(int steps) =>
      _box.put(_goalKey, steps.clamp(minGoal, maxGoal));

  /// The first day whose extra steps raise the calorie budget, or null while
  /// that is switched off.
  DateTime? get creditSince => _time(_creditSinceKey);

  Future<void> setCreditSince(DateTime? day) => day == null
      ? _box.delete(_creditSinceKey)
      : _box.put(_creditSinceKey, day.millisecondsSinceEpoch);

  DateTime? get lastSyncAt => _time(_lastSyncKey);

  Future<void> setLastSyncAt(DateTime at) =>
      _box.put(_lastSyncKey, at.millisecondsSinceEpoch);

  DateTime? _time(String key) {
    final millis = _box.get(key);
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Map<DateTime, int> get days => {
    for (final key in _box.keys.cast<String>())
      if (key.startsWith(_dayPrefix))
        DateTime.parse(key.substring(_dayPrefix.length)): _box.get(key)!,
  };

  Future<void> putDays(Map<DateTime, int> days) => _box.putAll({
    for (final MapEntry(:key, :value) in days.entries)
      '$_dayPrefix${dayKey(key)}': value,
  });

  /// Whether a calorie entry was ever written for [day]. One that was written
  /// and is no longer in the diary was deleted by the user, and stays deleted.
  bool wasCredited(DateTime day) =>
      _box.containsKey('$_creditPrefix${dayKey(day)}');

  Future<void> markCredited(DateTime day) =>
      _box.put('$_creditPrefix${dayKey(day)}', 1);

  Future<void> forgetCredited(DateTime day) =>
      _box.delete('$_creditPrefix${dayKey(day)}');

  Future<void> clear() => _box.clear();
}
