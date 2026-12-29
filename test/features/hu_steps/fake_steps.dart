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
    super.waterIntakeBox,
    super.fastingBox,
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

  /// Totals by package name, for reads of one source only.
  Map<String, Map<DateTime, int>> daysBySource = {};
  List<StepSource> sources = [];
  int stepsBetween = 0;
  bool granted = true;
  bool available = true;
  Object? error;

  /// Holds a read open so something else can happen meanwhile.
  Completer<void>? gate;

  final reads = <(DateTime, DateTime)>[];
  final intervals = <(DateTime, DateTime)>[];
  final readSourceNames = <String?>[];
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
    DateTime toExclusive, {
    String? source,
  }) async {
    reads.add((from, toExclusive));
    readSourceNames.add(source);
    await gate?.future;
    if (error != null) throw error!;
    return source == null ? days : daysBySource[source] ?? {};
  }

  @override
  Future<int> readStepsBetween(
    DateTime from,
    DateTime to, {
    String? source,
  }) async {
    intervals.add((from, to));
    return stepsBetween;
  }

  @override
  Future<List<StepSource>> readSources(DateTime today) async => sources;

  @override
  Future<String?> appLabel(String packageName) async => sources
      .where((source) => source.packageName == packageName)
      .firstOrNull
      ?.label;

  @override
  Future<bool> openHealthConnect() async => true;
}
