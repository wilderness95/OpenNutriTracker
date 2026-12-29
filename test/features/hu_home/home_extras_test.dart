import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/features/hu_home/domain/home_extras.dart';

import '../../fixture/user_entity_fixtures.dart';

class _Days extends Fake implements GetTrackedDayUsecase {
  final List<TrackedDayEntity> days;
  _Days(this.days);

  @override
  Future<List<TrackedDayEntity>> getTrackedDaysByRange(
    DateTime start,
    DateTime end,
  ) async => [
    for (final day in days)
      if (!day.day.isBefore(start) && !day.day.isAfter(end)) day,
  ];
}

class _User extends Fake implements GetUserUsecase {
  @override
  Future<UserEntity> getUserData() async => UserEntityFixtures
      .youngSedentaryMaleWantingToMaintainWeight
    ..targetWeightKg = 78;
}

class _Weights extends Fake implements GetWeightLogUsecase {
  @override
  Future<List<WeightLogEntity>> getAllEntries() async => [
    WeightLogEntity(date: DateTime(2026, 12), weightKg: 84),
    WeightLogEntity(date: DateTime(2026, 9), weightKg: 88),
  ];
}

void main() {
  final today = DateTime(2026, 3, 30);
  // Across the clock change of 29 March.
  DateTime back(int days) => DateTime(2026, 3, 30 - days);

  group('the streak', () {
    test('counts back to the first day missed', () {
      expect(streakUntil(today, {back(0), back(1), back(2), back(4)}), 3);
    });

    test('is not over because today is not on target yet', () {
      expect(streakUntil(today, {back(1), back(2)}), 2);
    });

    test('is over once yesterday was missed', () {
      expect(streakUntil(today, {back(2), back(3)}), 0);
      expect(streakUntil(today, {back(0), back(2)}), 1);
    });
  });

  test('on target means what it means in the Diary', () {
    expect(isDayOnTarget(eaten: 2499, goal: 2000), isTrue);
    expect(isDayOnTarget(eaten: 2500, goal: 2000), isFalse);
    expect(isDayOnTarget(eaten: 1001, goal: 2000), isTrue);
    expect(isDayOnTarget(eaten: 1000, goal: 2000), isFalse);
  });

  test('the way to the target weight, up or down', () {
    const losing = HomeExtras(firstWeightKg: 88, targetWeightKg: 78);
    expect(losing.weightProgress(83), 0.5);
    expect(losing.weightProgress(90), 0);
    expect(losing.weightProgress(77), 1);
    const gaining = HomeExtras(firstWeightKg: 60, targetWeightKg: 70);
    expect(gaining.weightProgress(62.5), 0.25);
    expect(const HomeExtras(firstWeightKg: 60).weightProgress(60), isNull);
    expect(
      const HomeExtras(
        firstWeightKg: 70,
        targetWeightKg: 70,
      ).weightProgress(71),
      1,
    );
  });

  test('reads the days with entries and the oldest weighing', () async {
    TrackedDayEntity day(int daysBack, double eaten) => TrackedDayEntity(
      day: back(daysBack),
      calorieGoal: 2000,
      caloriesTracked: eaten,
    );
    final extras = await GetHomeExtrasUsecase(
      _Days([day(0, 0), day(1, 1900), day(2, 2100), day(3, 3000)]),
      _User(),
      _Weights(),
    )(today);
    expect(extras.days, {
      back(1): (eaten: 1900.0, goal: 2000.0),
      back(2): (eaten: 2100.0, goal: 2000.0),
      back(3): (eaten: 3000.0, goal: 2000.0),
    });
    expect(extras.streak, 2);
    expect(extras.firstWeightKg, 88);
    expect(extras.targetWeightKg, 78);
  });
}
