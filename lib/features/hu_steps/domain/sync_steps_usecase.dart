import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:opennutritracker/core/data/data_source/health/health_connect_workout_reader.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';
import 'package:opennutritracker/features/hu_steps/domain/step_credit_calc.dart';
import 'package:opennutritracker/features/hu_steps/domain/step_credit_writer.dart';

/// Copies daily step totals from Health Connect into the diary.
class SyncStepsUsecase {
  /// Health Connect lets an app read no further back than 30 days before it
  /// was granted access.
  static const backfillDays = 30;

  /// Days before the last sync that are read again: a watch can deliver
  /// yesterday's steps this morning.
  static const overlapDays = 2;

  static const minimumInterval = Duration(minutes: 1);
  static const rateLimitBackoff = Duration(minutes: 30);

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  final _log = Logger('SyncStepsUsecase');
  final StepsHealthSource _source;
  final StepsStore _store;
  final StepCreditWriter _creditWriter;
  final GetUserUsecase _getUser;

  Future<bool>? _inFlight;
  String? _inFlightProfileId;
  DateTime? _rateLimitedUntil;

  SyncStepsUsecase(
    this._source,
    this._store,
    this._creditWriter,
    this._getUser,
  );

  /// The background entry point, on app start and resume. Never throws: there
  /// is nobody to show an error to. Returns whether the calorie budget of a
  /// day changed.
  Future<bool> syncIfDue({required String creditLabel}) async {
    try {
      final now = clock();
      if (_rateLimitedUntil?.isAfter(now) ?? false) return false;
      final book = await _store.open();
      if (!book.enabled) return false;
      final last = book.lastSyncAt;
      if (last != null &&
          !last.isAfter(now) &&
          now.difference(last) < minimumInterval) {
        return false;
      }
      return await syncNow(creditLabel: creditLabel);
    } catch (error, stackTrace) {
      if (HealthConnectWorkoutReader.isRateLimited(error)) {
        _rateLimitedUntil = clock().add(rateLimitBackoff);
      }
      _log.warning('Background step sync failed', error, stackTrace);
      return false;
    }
  }

  /// Syncs now, or joins the sync already running for this profile. Throws
  /// what the platform throws, e.g. for a revoked permission.
  Future<bool> syncNow({required String creditLabel}) {
    final profileId = _store.activeProfileId;
    final running = _inFlight;
    if (running != null && _inFlightProfileId == profileId) return running;
    final run = _sync(creditLabel);
    _inFlight = run;
    _inFlightProfileId = profileId;
    return run.whenComplete(() {
      if (identical(_inFlight, run)) _inFlight = null;
    });
  }

  Future<bool> _sync(String creditLabel) async {
    final startedOn = ProfileStamp.now();
    final book = await _store.open();
    if (!book.enabled) return false;
    final now = clock();
    final today = DateTime(now.year, now.month, now.day);
    final last = book.lastSyncAt;
    final oldest = _daysBefore(today, backfillDays - 1);
    var from = last == null
        ? oldest
        : _daysBefore(DateTime(last.year, last.month, last.day), overlapDays);
    if (from.isBefore(oldest) || from.isAfter(today)) from = oldest;

    final days = await _source.readDailySteps(
      from,
      _daysBefore(today, -1),
      source: book.source,
    );
    // Switched off while the read was out: record nothing more.
    if (!book.enabled) return false;
    await book.putDays(days);
    await book.setLastSyncAt(now);
    return _updateCredits(book, today, creditLabel, startedOn);
  }

  /// Brings today's and yesterday's calorie entries up to date; yesterday's
  /// because its last steps usually arrive after midnight.
  Future<bool> _updateCredits(
    StepsBook book,
    DateTime today,
    String label,
    ProfileStamp startedOn,
  ) async {
    final since = book.creditSince;
    if (since == null) return false;
    var changed = false;
    for (final day in [_daysBefore(today, 1), today]) {
      if (day.isBefore(since)) continue;
      final steps = book.days[day];
      if (steps == null) continue;
      final activities = await _creditWriter.activitiesOn(day);
      if (!startedOn.isCurrent) return changed;
      final user = await _getUser.getUserData();
      final extra = StepCreditCalc.extraSteps(
        steps: steps,
        workoutSteps: await _stepsDuring(activities, book.source),
        pal: user.pal,
      );
      changed |= await _creditWriter.setCredit(
        book,
        day,
        kcal: StepCreditCalc.kcal(
          extraSteps: extra,
          weightKg: user.weightKG,
          heightCm: user.heightCM,
        ),
        minutes: StepCreditCalc.minutes(extra),
        label: label,
        startedOn: startedOn,
      );
    }
    return changed;
  }

  /// Steps taken during imported workouts. A manually logged activity carries
  /// no reliable start time, so its steps cannot be told apart.
  Future<int> _stepsDuring(
    List<UserActivityEntity> activities,
    String? source,
  ) async {
    var steps = 0;
    for (final activity in activities) {
      if (activity.externalId == null ||
          StepCreditWriter.isStepEntry(activity) ||
          activity.duration <= 0) {
        continue;
      }
      steps += StepCreditCalc.workoutSteps(
        recorded: await _source.readStepsBetween(
          activity.date,
          activity.date.add(
            Duration(seconds: (activity.duration * 60).round()),
          ),
          source: source,
        ),
        minutes: activity.duration,
        activityCode: activity.physicalActivityEntity.code,
      );
    }
    return steps;
  }

  /// Counts the steps of [packageName] only, or Health Connect's merged total
  /// for null, and reads the last 30 days again. A day the new source knows
  /// nothing about keeps its count, except today, which would otherwise show
  /// the old source's steps until the new one delivers.
  Future<bool> setSource(
    String? packageName, {
    required String creditLabel,
  }) async {
    final book = await _store.open();
    if (book.source == packageName) return false;
    try {
      // It still reads the old source, and must not be the last to write.
      await _inFlight;
    } catch (_) {
      // Reported to whoever started it.
    }
    await book.setSource(packageName);
    final now = clock();
    final today = DateTime(now.year, now.month, now.day);
    if (book.days.containsKey(today)) await book.putDays({today: 0});
    await book.setLastSyncAt(null);
    return syncNow(creditLabel: creditLabel);
  }

  /// Switches the calorie credit. Off also takes today's entry back out.
  Future<bool> setCreditEnabled(
    bool enabled, {
    required String creditLabel,
  }) async {
    final startedOn = ProfileStamp.now();
    final book = await _store.open();
    final now = clock();
    final today = DateTime(now.year, now.month, now.day);
    if (enabled) {
      await book.setCreditSince(today);
      // Asking for the credit again outweighs an entry deleted earlier today.
      await book.forgetCredited(today);
      return _updateCredits(book, today, creditLabel, startedOn);
    }
    await book.setCreditSince(null);
    return _creditWriter.setCredit(
      book,
      today,
      kcal: 0,
      minutes: 0,
      label: creditLabel,
      startedOn: startedOn,
    );
  }

  /// Calendar arithmetic, so a clock change cannot shift the date.
  static DateTime _daysBefore(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day - days);
}
