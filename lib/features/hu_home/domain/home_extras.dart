import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';

/// What Home shows beside today: the last days, the streak, and how far the
/// weight has come. Upstream's `HomeBloc` does not know any of it.
class HomeExtras extends Equatable {
  /// Eaten and goal of the tracked days that have entries, by date.
  final Map<DateTime, ({double eaten, double goal})> days;

  /// Days on target in a row. Today adds to it once it is on target, and does
  /// not end it before that.
  final int streak;
  final double? targetWeightKg;

  /// The oldest weighing: where the way to the target began.
  final double? firstWeightKg;

  const HomeExtras({
    this.days = const {},
    this.streak = 0,
    this.targetWeightKg,
    this.firstWeightKg,
  });

  /// How much of the way to the target weight is behind, 0 to 1.
  double? weightProgress(double nowKg) {
    final target = targetWeightKg;
    final first = firstWeightKg;
    if (target == null || first == null) return null;
    if (first == target) return 1;
    return ((first - nowKg) / (first - target)).clamp(0.0, 1.0);
  }

  @override
  List<Object?> get props => [days, streak, targetWeightKg, firstWeightKg];
}

/// The rule behind the Diary's and Trends' colours, without their theme.
bool isDayOnTarget({required double eaten, required double goal}) =>
    eaten > goal
    ? eaten - goal < TrackedDayEntity.maxKcalDifferenceOverGoal
    : goal - eaten < TrackedDayEntity.maxKcalDifferenceUnderGoal;

/// Counts back from [today] over [onTarget].
int streakUntil(DateTime today, Set<DateTime> onTarget) {
  DateTime back(int days) =>
      DateTime(today.year, today.month, today.day - days);
  var streak = onTarget.contains(back(0)) ? 1 : 0;
  for (var i = 1; onTarget.contains(back(i)); i++) {
    streak++;
  }
  return streak;
}

class GetHomeExtrasUsecase {
  final GetTrackedDayUsecase _days;
  final GetUserUsecase _user;
  final GetWeightLogUsecase _weights;

  const GetHomeExtrasUsecase(this._days, this._user, this._weights);

  /// [today] is the day Home shows, under the configured start of the day.
  Future<HomeExtras> call(DateTime today) async {
    final rows = await _days.getTrackedDaysByRange(
      // Longer streaks than a year stop there.
      DateTime(today.year - 1, today.month, today.day),
      DateTime(today.year, today.month, today.day, 23, 59, 59),
    );
    final days = {
      for (final row in rows)
        if (row.hasConsumed)
          DateTime(row.day.year, row.day.month, row.day.day): (
            eaten: row.caloriesTracked,
            goal: row.calorieGoal,
          ),
    };
    final weights = await _weights.getAllEntries()
      ..sort((a, b) => a.date.compareTo(b.date));
    return HomeExtras(
      days: days,
      streak: streakUntil(today, {
        for (final MapEntry(:key, :value) in days.entries)
          if (isDayOnTarget(eaten: value.eaten, goal: value.goal)) key,
      }),
      targetWeightKg: (await _user.getUserData()).targetWeightKg,
      firstWeightKg: weights.firstOrNull?.weightKg,
    );
  }
}
