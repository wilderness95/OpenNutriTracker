import 'dart:math' show max;

import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/domain/entity/physical_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/log_user_activity_usecase.dart';
import 'package:opennutritracker/core/utils/calc/macro_calc.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';

/// Keeps one diary activity per day in step with the calories its extra steps
/// are worth.
///
/// An ordinary activity, so the budget, the diary, the export and deletion all
/// treat it like any other. A deleted entry is not written again, and one the
/// user edited is left as they set it.
class StepCreditWriter {
  static const _idPrefix = 'steps:';

  final UserActivityRepository _activities;
  final LogUserActivityUsecase _logActivity;
  final AddTrackedDayUsecase _trackedDays;
  final ConfigRepository _config;

  StepCreditWriter(
    this._activities,
    this._logActivity,
    this._trackedDays,
    this._config,
  );

  static bool isStepEntry(UserActivityEntity activity) =>
      activity.externalId?.startsWith(_idPrefix) ?? false;

  Future<List<UserActivityEntity>> activitiesOn(DateTime day) async {
    final config = await _config.getConfig();
    return _activities.getAllUserActivityByDate(
      day,
      dayStartOffsetHours: config.dayStartOffsetHours,
      dayStartOffsetMinutes: config.dayStartOffsetMinutes,
    );
  }

  /// Makes [day]'s entry worth [kcal], and removes it at 0. Returns whether
  /// the diary changed.
  Future<bool> setCredit(
    StepsBook book,
    DateTime day, {
    required double kcal,
    required double minutes,
    required String label,
    required ProfileStamp startedOn,
  }) async {
    // Under a calorie an entry is noise; dropping it here also means a stored
    // entry is always at least 1 kcal away from "none".
    final credit = kcal < 1 ? 0.0 : kcal;
    final externalId = '$_idPrefix${dayKey(day)}';
    final changed = await withTrackedDayLockOnProfile(() async {
      final current = (await activitiesOn(
        day,
      )).where((activity) => activity.externalId == externalId).firstOrNull;
      if (current == null) {
        if (credit == 0 || book.wasCredited(day)) return false;
      } else {
        final edited = current.burnedKcal != current.sourceReportedKcal;
        if (edited || (current.burnedKcal - credit).abs() < 1) return false;
        await _remove(current, day);
        if (credit == 0) {
          await book.forgetCredited(day);
          return true;
        }
      }
      await _logActivity.logActivity(
        UserActivityEntity(
          IdGenerator.getUniqueID(),
          minutes,
          credit,
          await _momentOn(day),
          PhysicalActivityEntity.customNamed(label),
          userKcal: credit,
          externalId: externalId,
          sourceReportedKcal: credit,
        ),
        day: day,
      );
      await book.markCredited(day);
      return true;
    }, startedOn: startedOn);
    return changed ?? false;
  }

  /// A moment the diary lists under [day]: noon, or just past the configured
  /// start of the day when that is later still.
  Future<DateTime> _momentOn(DateTime day) async {
    final start = (await _config.getConfig()).dayStartOffsetTotalMinutes;
    return DateTime(day.year, day.month, day.day, 0, max(12 * 60, start + 1));
  }

  Future<void> _remove(UserActivityEntity entry, DateTime day) async {
    await _activities.deleteUserActivity(entry);
    final kcal = entry.burnedKcal;
    await _trackedDays.reduceDayCalorieGoal(day, kcal);
    await _trackedDays.reduceDayMacroGoals(
      day,
      carbsAmount: MacroCalc.getTotalCarbsGoal(kcal),
      fatAmount: MacroCalc.getTotalFatsGoal(kcal),
      proteinAmount: MacroCalc.getTotalProteinsGoal(kcal),
    );
  }
}
