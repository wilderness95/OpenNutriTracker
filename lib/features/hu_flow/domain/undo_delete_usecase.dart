import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';

/// Takes the deletion of a logged food back.
///
/// The stored rows return under the keys they had, which puts the entry back
/// in its old place in the list, and its day's totals get it back too.
class UndoDeleteUsecase {
  final HiveDBProvider _db;
  final AddTrackedDayUsecase _trackedDays;

  UndoDeleteUsecase(this._db, this._trackedDays);

  /// Call before the deletion; the returned function undoes it. That does
  /// nothing once another profile is active.
  Future<void> Function() remember(IntakeEntity intake) {
    final profile = ProfileStamp.now();
    final rows = {
      for (final MapEntry(:key, :value) in _db.intakeBox.toMap().entries)
        if (value.id == intake.id) key: value,
    };
    return () => withTrackedDayLockOnProfile(() async {
      if (rows.isEmpty) return;
      await _db.intakeBox.putAll(rows);
      // Filed by its own time, as when it was first logged.
      final day = intake.dateTime;
      await _trackedDays.addDayCaloriesTracked(day, intake.totalKcal);
      await _trackedDays.addDayMacrosTracked(
        day,
        carbsTracked: intake.totalCarbsGram,
        fatTracked: intake.totalFatsGram,
        proteinTracked: intake.totalProteinsGram,
      );
    }, startedOn: profile);
  }
}
