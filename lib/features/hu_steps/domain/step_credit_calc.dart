import 'dart:math' show max;

import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';

/// What a day's extra steps are worth in calories.
///
/// The calorie goal already contains everyday walking through the activity
/// level, so only steps above what that level stands for count, and steps
/// taken during an imported workout do not: the workout brought its own
/// calories.
class StepCreditCalc {
  StepCreditCalc._();

  /// Steps a day each activity level already covers: the upper bounds of
  /// "sedentary", "low active", "somewhat active" and "active" in
  /// Tudor-Locke & Bassett, Sports Med 2004;34(1):1-8.
  static int includedSteps(UserPALEntity pal) => switch (pal) {
    UserPALEntity.sedentary => 5000,
    UserPALEntity.lowActive => 7500,
    UserPALEntity.active => 10000,
    UserPALEntity.veryActive => 12500,
  };

  static int extraSteps({
    required int steps,
    required int workoutSteps,
    required UserPALEntity pal,
  }) => max(0, steps - workoutSteps - includedSteps(pal));

  /// Steps to take out for one imported workout.
  ///
  /// An app that writes a single record for the whole day leaves only a few
  /// steps a minute in any stretch of it. For a walk or a run that cannot be
  /// right, so a usual cadence stands in: 100 steps a minute walking, 160
  /// running.
  static int workoutSteps({
    required int recorded,
    required double minutes,
    required String activityCode,
  }) {
    final cadence = switch (activityCode) {
      '17160' || '17080' => 100, // walking, hiking
      '12150' || '12180' => 160, // running, treadmill
      _ => null,
    };
    if (cadence == null || recorded >= minutes * 30) return recorded;
    return (minutes * cadence).round();
  }

  /// Net cost of level walking, 0.5 kcal per kg and km (the ACSM walking
  /// equation's 0.1 ml O2/kg/m at 5 kcal per litre), over a step length of
  /// 0.414 × height. Net, because resting energy is in the goal already.
  static double kcal({
    required int extraSteps,
    required double weightKg,
    required double heightCm,
  }) {
    final km = extraSteps * 0.414 * heightCm / 100 / 1000;
    return 0.5 * weightKg * km;
  }

  /// Walking time at 100 steps a minute, for the diary entry's duration.
  static double minutes(int extraSteps) => extraSteps / 100;
}
