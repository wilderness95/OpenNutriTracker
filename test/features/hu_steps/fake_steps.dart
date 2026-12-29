import 'dart:async';

import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';

import '../../helpers/memory_hive_db_provider.dart';

/// Boxes per profile, as the real provider keeps them.
class StepsHiveProvider extends MemoryHiveDBProvider {
  String _suffix = '';

  StepsHiveProvider({
    super.configBox,
    super.userActivityBox,
    super.trackedDayBox,
    super.userBox,
    super.intakeBox,
    super.recipeBox,
    super.customMealBox,
    super.weightLogBox,
    super.customActivityTemplateBox,
    super.favouriteMealBox,
  });

  @override
  String get activeBoxSuffix => _suffix;

  void switchTo(String profileId) {
    activeProfileId = profileId;
    _suffix = '_$profileId';
    notifyListeners();
  }
}

/// Health Connect without a phone.
class FakeStepsSource implements StepsHealthSource {
  Map<DateTime, int> days = {};
  int stepsBetween = 0;
  bool granted = true;
  bool available = true;
  Object? error;

  /// Holds a read open so something else can happen meanwhile.
  Completer<void>? gate;

  final reads = <(DateTime, DateTime)>[];
  final intervals = <(DateTime, DateTime)>[];
  int permissionRequests = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return granted;
  }

  @override
  Future<Map<DateTime, int>> readDailySteps(
    DateTime from,
    DateTime toExclusive,
  ) async {
    reads.add((from, toExclusive));
    await gate?.future;
    if (error != null) throw error!;
    return days;
  }

  @override
  Future<int> readStepsBetween(DateTime from, DateTime to) async {
    intervals.add((from, to));
    return stepsBetween;
  }

  @override
  Future<bool> openHealthConnect() async => true;
}
