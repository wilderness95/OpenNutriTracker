import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:health/health.dart';

/// Step totals from Health Connect. An interface so everything above it can be
/// tested without a phone.
abstract class StepsHealthSource {
  Future<bool> isAvailable();

  /// Asks for the step permission and reports whether it is held afterwards.
  Future<bool> requestPermission();

  /// Totals per calendar day in `[from, toExclusive)`. Days without data are
  /// absent. Throws when the platform refuses the read.
  Future<Map<DateTime, int>> readDailySteps(
    DateTime from,
    DateTime toExclusive,
  );

  Future<int> readStepsBetween(DateTime from, DateTime to);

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
    DateTime toExclusive,
  ) async {
    final days = await _channel.invokeMapMethod<String, int>('readDailySteps', {
      'from': dayKey(from),
      'toExclusive': dayKey(toExclusive),
    });
    return {
      for (final MapEntry(:key, :value) in (days ?? const {}).entries)
        DateTime.parse(key): value,
    };
  }

  @override
  Future<int> readStepsBetween(DateTime from, DateTime to) async =>
      await _channel.invokeMethod<int>('readStepsBetween', {
        'fromMillis': from.millisecondsSinceEpoch,
        'toMillis': to.millisecondsSinceEpoch,
      }) ??
      0;

  @override
  Future<bool> openHealthConnect() async =>
      await _channel.invokeMethod<bool>('openHealthConnect') ?? false;
}

/// `yyyy-MM-dd` of [day]'s calendar date.
String dayKey(DateTime day) =>
    '${'${day.year}'.padLeft(4, '0')}-'
    '${'${day.month}'.padLeft(2, '0')}-'
    '${'${day.day}'.padLeft(2, '0')}';
