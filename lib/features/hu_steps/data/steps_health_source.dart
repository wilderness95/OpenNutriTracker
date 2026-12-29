import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:health/health.dart';

/// An app, or the phone itself, that records steps in Health Connect.
class StepSource {
  final String packageName;

  /// The app's name; null when Android does not tell.
  final String? label;
  final int stepsToday;

  const StepSource(this.packageName, {this.label, this.stepsToday = 0});

  /// Health Connect counts steps with the phone's own sensor as soon as any
  /// app may read them. It files them under "android", since June 2026 under
  /// a generated name.
  static bool isPhone(String packageName) =>
      packageName == 'android' ||
      packageName.startsWith('com.android.healthconnect.phone');
}

/// Step totals from Health Connect. An interface so everything above it can be
/// tested without a phone.
abstract class StepsHealthSource {
  Future<bool> isAvailable();

  /// Asks for the step permission and reports whether it is held afterwards.
  Future<bool> requestPermission();

  /// Totals per calendar day in `[from, toExclusive)`. Days without data are
  /// absent. Throws when the platform refuses the read.
  ///
  /// [source] is the package name of the one app to count; null takes Health
  /// Connect's own merged total.
  Future<Map<DateTime, int>> readDailySteps(
    DateTime from,
    DateTime toExclusive, {
    String? source,
  });

  Future<int> readStepsBetween(DateTime from, DateTime to, {String? source});

  /// Who recorded steps in the last week, with their totals for [today].
  Future<List<StepSource>> readSources(DateTime today);

  Future<String?> appLabel(String packageName);

  /// Opens Health Connect itself; false when it cannot be opened.
  Future<bool> openHealthConnect();
}

/// Reads through `HealthConnectStepsReader.kt`. The `health` plugin is only
/// used for the permission dialog: its own permission check runs in a
/// coroutine without an exception handler and can end the process (see
/// `HealthConnectWorkoutReader`).
class HealthConnectStepsSource implements StepsHealthSource {
  static const channelName = 'com.opennutritracker/steps';

  final MethodChannel _channel;
  final Health _health;

  HealthConnectStepsSource({MethodChannel? channel, Health? health})
    : _channel = channel ?? const MethodChannel(channelName),
      _health = health ?? Health();

  @override
  Future<bool> isAvailable() async =>
      Platform.isAndroid && await _health.isHealthConnectAvailable();

  @override
  Future<bool> requestPermission() async {
    if (await _hasPermission()) return true;
    await _health.requestAuthorization(
      const [HealthDataType.STEPS],
      permissions: const [HealthDataAccess.READ],
    );
    return _hasPermission();
  }

  Future<bool> _hasPermission() async =>
      await _channel.invokeMethod<bool>('hasPermission') ?? false;

  @override
  Future<Map<DateTime, int>> readDailySteps(
    DateTime from,
    DateTime toExclusive, {
    String? source,
  }) async {
    final days = await _channel.invokeMapMethod<String, int>('readDailySteps', {
      'from': dayKey(from),
      'toExclusive': dayKey(toExclusive),
      'source': source,
    });
    return {
      for (final MapEntry(:key, :value) in (days ?? const {}).entries)
        DateTime.parse(key): value,
    };
  }

  @override
  Future<int> readStepsBetween(
    DateTime from,
    DateTime to, {
    String? source,
  }) async =>
      await _channel.invokeMethod<int>('readStepsBetween', {
        'fromMillis': from.millisecondsSinceEpoch,
        'toMillis': to.millisecondsSinceEpoch,
        'source': source,
      }) ??
      0;

  @override
  Future<List<StepSource>> readSources(DateTime today) async {
    final sources = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'readSources',
      {'today': dayKey(today)},
    );
    return [
      for (final source in sources ?? const <Map<Object?, Object?>>[])
        StepSource(
          source['packageName']! as String,
          label: source['label'] as String?,
          stepsToday: source['stepsToday']! as int,
        ),
    ];
  }

  @override
  Future<String?> appLabel(String packageName) =>
      _channel.invokeMethod<String>('appLabel', {'packageName': packageName});

  @override
  Future<bool> openHealthConnect() async =>
      await _channel.invokeMethod<bool>('openHealthConnect') ?? false;
}

/// `yyyy-MM-dd` of [day]'s calendar date.
String dayKey(DateTime day) =>
    '${'${day.year}'.padLeft(4, '0')}-'
    '${'${day.month}'.padLeft(2, '0')}-'
    '${'${day.day}'.padLeft(2, '0')}';
