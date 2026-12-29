import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/tracked_day_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/data_source/user_data_source.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/user_repository.dart';
import 'package:opennutritracker/core/domain/entity/physical_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_activity_usercase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/log_user_activity_usecase.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';
import 'package:opennutritracker/features/hu_steps/domain/step_credit_calc.dart';
import 'package:opennutritracker/features/hu_steps/domain/step_credit_writer.dart';
import 'package:opennutritracker/features/hu_steps/domain/steps_backup.dart';
import 'package:opennutritracker/features/hu_steps/domain/sync_steps_usecase.dart';

import '../../fixture/user_entity_fixtures.dart';
import '../../helpers/hive_test_setup.dart';
import 'fake_steps.dart';

void main() {
  final today = DateTime(2026, 5, 23);
  final yesterday = DateTime(2026, 5, 22);
  final user = UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight;

  late DateTime now;
  late Box<UserActivityDBO> activityBox;
  late StepsHiveProvider provider;
  late FakeStepsSource source;
  late StepsStore store;
  late StepsBook book;
  late ConfigDataSource configDataSource;
  late UserActivityRepository activities;
  late TrackedDayRepository trackedDays;
  late GetKcalGoalUsecase getKcalGoal;
  late SyncStepsUsecase sync;

  setUpAll(registerHiveAdaptersOnce);

  setUp(() async {
    Hive.init('.');
    final configBox = await Hive.openBox<ConfigDBO>('steps_config_test');
    activityBox = await Hive.openBox<UserActivityDBO>('steps_activity_test');
    final trackedDayBox = await Hive.openBox<TrackedDayDBO>(
      'steps_tracked_day_test',
    );
    final userBox = await Hive.openBox<UserDBO>('steps_user_test');
    for (final box in [configBox, activityBox, trackedDayBox, userBox]) {
      await box.clear();
    }
    provider = StepsHiveProvider(
      configBox: configBox,
      userActivityBox: activityBox,
      trackedDayBox: trackedDayBox,
      userBox: userBox,
    );
    configDataSource = ConfigDataSource(provider);
    await configDataSource.initializeConfig();
    final configRepository = ConfigRepository(configDataSource);
    activities = UserActivityRepository(UserActivityDataSource(provider));
    trackedDays = TrackedDayRepository(TrackedDayDataSource(provider));
    final userRepository = UserRepository(UserDataSource(provider));
    await userRepository.updateUserData(user);
    getKcalGoal = GetKcalGoalUsecase(
      userRepository,
      configRepository,
      activities,
    );
    final addTrackedDay = AddTrackedDayUsecase(trackedDays);

    source = FakeStepsSource();
    store = StepsStore(provider);
    book = await store.open();
    await book.clear();
    await book.setEnabled(true);
    sync = SyncStepsUsecase(
      source,
      store,
      StepCreditWriter(
        activities,
        LogUserActivityUsecase(
          AddUserActivityUsecase(activities),
          addTrackedDay,
          getKcalGoal,
          GetMacroGoalUsecase(configRepository),
        ),
        addTrackedDay,
        configRepository,
      ),
      GetUserUsecase(userRepository),
    );
    now = DateTime(2026, 5, 23, 18);
    SyncStepsUsecase.clock = () => now;
  });

  tearDown(() async {
    SyncStepsUsecase.clock = DateTime.now;
    await Hive.close();
    await Hive.deleteFromDisk();
  });

  Future<bool> syncNow() => sync.syncNow(creditLabel: 'Steps');
  Future<bool> syncIfDue() => sync.syncIfDue(creditLabel: 'Steps');
  Future<double> goalOn(DateTime day) async =>
      (await trackedDays.getTrackedDay(day))!.calorieGoal;
  double worth(int extra) => StepCreditCalc.kcal(
    extraSteps: extra,
    weightKg: user.weightKG,
    heightCm: user.heightCM,
  );

  group('what is read', () {
    test('the first sync covers 30 days up to and including today', () async {
      source.days = {today: 6000};

      await syncNow();

      expect(source.reads.single, (
        DateTime(2026, 4, 24),
        DateTime(2026, 5, 24),
      ));
      expect(book.days, {today: 6000});
      expect(book.lastSyncAt, now);
    });

    test('later syncs start two days before the last one', () async {
      await syncNow();
      now = DateTime(2026, 5, 24, 8);
      source.days = {today: 9100, DateTime(2026, 5, 24): 300};

      await syncNow();

      expect(source.reads.last, (DateTime(2026, 5, 21), DateTime(2026, 5, 25)));
      expect(book.days[today], 9100);
    });

    test(
      'a sync after a long pause reads no further back than 30 days',
      () async {
        await syncNow();
        now = DateTime(2026, 9, 1, 8);
        await syncNow();
        expect(source.reads.last.$1, DateTime(2026, 8, 3));
      },
    );

    test('a day Health Connect no longer returns keeps its count', () async {
      source.days = {yesterday: 5000, today: 1000};
      await syncNow();
      source.days = {today: 1500};
      await syncNow();
      expect(book.days, {yesterday: 5000, today: 1500});
    });
  });

  group('one source only', () {
    const watch = 'com.heytap.health.international';

    Future<bool> choose(String? source) =>
        sync.setSource(source, creditLabel: 'Extra steps');

    test('replaces the merged totals, reading all 30 days again', () async {
      source.days = {yesterday: 13000, today: 12875};
      source.daysBySource[watch] = {yesterday: 9500, today: 9000};
      await syncNow();
      await choose(watch);
      expect(book.source, watch);
      expect(book.days, {yesterday: 9500, today: 9000});
      expect(source.reads.last.$1, DateTime(2026, 4, 24));

      await syncNow();
      expect(source.readSourceNames, [null, watch, watch]);

      await choose(null);
      expect(book.source, isNull);
      expect(book.days[today], 12875);
    });

    test('keeps past days it knows nothing about, but not today', () async {
      source.days = {yesterday: 7000, today: 3000};
      await syncNow();
      await choose(watch);
      expect(book.days, {yesterday: 7000, today: 0});
    });

    test('a read of the old source does not overwrite the new one', () async {
      source.days = {today: 12875};
      source.daysBySource[watch] = {today: 9000};
      source.gate = Completer<void>();
      final old = syncNow();
      final chosen = choose(watch);
      source.gate!.complete();
      await old;
      await chosen;
      expect(book.days, {today: 9000});
    });

    test('is still chosen after a failed read, which is made up for', () async {
      source.daysBySource[watch] = {yesterday: 9500, today: 9000};
      await syncNow();
      source.error = StateError('gone');
      await expectLater(choose(watch), throwsStateError);
      source.error = null;
      await syncNow();
      expect(book.days, {yesterday: 9500, today: 9000});
    });
  });

  test('a workout inside a whole-day record is taken out by cadence', () {
    int steps(int recorded, String code) => StepCreditCalc.workoutSteps(
      recorded: recorded,
      minutes: 60,
      activityCode: code,
    );
    expect(steps(500, '12150'), 9600);
    expect(steps(500, '17160'), 6000);
    // Plausible as recorded: left alone.
    expect(steps(4000, '17160'), 4000);
    // Cycling: nothing to compare with.
    expect(steps(500, '01015'), 500);
  });

  group('when it runs', () {
    test('not while sync is off', () async {
      await book.setEnabled(false);
      expect(await syncIfDue(), isFalse);
      expect(source.reads, isEmpty);
    });

    test('at most once a minute in the background', () async {
      await syncIfDue();
      now = now.add(const Duration(seconds: 30));
      await syncIfDue();
      expect(source.reads, hasLength(1));
      now = now.add(const Duration(seconds: 31));
      await syncIfDue();
      expect(source.reads, hasLength(2));
    });

    test('a clock set back does not stop it', () async {
      await syncIfDue();
      now = now.subtract(const Duration(days: 3));
      await syncIfDue();
      expect(source.reads, hasLength(2));
    });

    test(
      'a failure is swallowed in the background, thrown on request',
      () async {
        source.error = PlatformException(code: 'permission_denied');
        expect(await syncIfDue(), isFalse);
        await expectLater(syncNow(), throwsA(isA<PlatformException>()));
        expect(book.lastSyncAt, isNull);
      },
    );

    test('backs off for half an hour once rate limited', () async {
      source.error = PlatformException(code: 'health_connect_rate_limited');
      await syncIfDue();
      source.error = null;
      now = now.add(const Duration(minutes: 29));
      await syncIfDue();
      expect(source.reads, hasLength(1));
      now = now.add(const Duration(minutes: 2));
      await syncIfDue();
      expect(source.reads, hasLength(2));
    });

    test('a second caller joins the running sync', () async {
      source.gate = Completer();
      final first = syncNow();
      final second = syncNow();
      await pumpEventQueue();
      source.gate!.complete();
      await Future.wait([first, second]);
      expect(source.reads, hasLength(1));
    });

    test('steps read for one profile never land in another', () async {
      source.gate = Completer();
      source.days = {today: 7777};
      final running = syncNow();
      await pumpEventQueue();
      provider.switchTo('profile-b');
      source.gate!.complete();
      await running;

      expect(book.days, {today: 7777});
      expect((await store.open()).days, isEmpty);
    });

    test('switching off during a read records nothing', () async {
      source.gate = Completer();
      source.days = {today: 7777};
      final running = syncNow();
      await pumpEventQueue();
      await book.setEnabled(false);
      source.gate!.complete();
      await running;
      expect(book.days, isEmpty);
    });
  });

  group('calorie credit', () {
    Future<bool> credit(bool on) =>
        sync.setCreditEnabled(on, creditLabel: 'Steps');

    test('is off by default: steps leave the calorie goal alone', () async {
      source.days = {today: 20000};
      expect(await syncNow(), isFalse);
      expect(activityBox.values, isEmpty);
      expect(await trackedDays.getTrackedDay(today), isNull);
    });

    test(
      'raises the goal by the extra steps, once, and follows them',
      () async {
        final base = await getKcalGoal.getKcalGoal(totalKcalActivitiesParam: 0);
        source.days = {today: 8000};
        await syncNow();

        expect(await credit(true), isTrue);
        expect(await goalOn(today), closeTo(base + worth(3000), 0.01));

        expect(await syncNow(), isFalse, reason: 'nothing new');
        source.days = {today: 11000};
        expect(await syncNow(), isTrue);

        expect(activityBox.values, hasLength(1));
        expect(activityBox.values.single.externalId, 'steps:2026-05-23');
        expect(await goalOn(today), closeTo(base + worth(6000), 0.01));
      },
    );

    test('starts on the day it is switched on', () async {
      source.days = {yesterday: 20000, today: 6000};
      await syncNow();
      await credit(true);
      expect(activityBox.values, hasLength(1));
      expect(await trackedDays.getTrackedDay(yesterday), isNull);
    });

    test('still updates yesterday, whose last steps arrive today', () async {
      source.days = {today: 6000};
      await syncNow();
      await credit(true);
      now = DateTime(2026, 5, 24, 7);
      source.days = {today: 9000};
      await syncNow();
      expect(activityBox.values.single.burnedKcal, closeTo(worth(4000), 0.01));
    });

    test('leaves out the steps of an imported workout', () async {
      final start = DateTime(2026, 5, 23, 7);
      await activities.addUserActivity(
        UserActivityEntity(
          'run',
          60,
          500,
          start,
          PhysicalActivityEntity.customNamed('Run'),
          externalId: 'hc-1',
        ),
      );
      source.days = {today: 15000};
      source.stepsBetween = 8000;
      await syncNow();
      await credit(true);

      expect(source.intervals.single, (
        start,
        start.add(const Duration(hours: 1)),
      ));
      expect(
        activityBox.values
            .firstWhere((a) => a.externalId == 'steps:2026-05-23')
            .burnedKcal,
        closeTo(worth(2000), 0.01),
      );
    });

    test('an entry the user deleted is not written again', () async {
      source.days = {today: 9000};
      await syncNow();
      await credit(true);
      await activityBox.clear();
      source.days = {today: 12000};
      expect(await syncNow(), isFalse);
      expect(activityBox.values, isEmpty);

      await credit(true);
      expect(activityBox.values, hasLength(1), reason: 'asked for again');
    });

    test(
      'an entry the user edited is left alone, also when switched off',
      () async {
        source.days = {today: 9000};
        await syncNow();
        await credit(true);
        await activities.updateUserActivity(
          activityBox.values.single.id,
          0,
          50,
          userKcal: 50,
        );
        source.days = {today: 12000};
        expect(await syncNow(), isFalse);
        expect(await credit(false), isFalse);
        expect(activityBox.values.single.burnedKcal, 50);
      },
    );

    test('switching it off gives the goal back', () async {
      final base = await getKcalGoal.getKcalGoal(totalKcalActivitiesParam: 0);
      source.days = {today: 9000};
      await syncNow();
      await credit(true);
      expect(await credit(false), isTrue);
      expect(activityBox.values, isEmpty);
      expect(await goalOn(today), closeTo(base, 0.01));
      expect(await syncNow(), isFalse);
      expect(activityBox.values, isEmpty);
    });

    test('is listed on its own day under any start of the day', () async {
      for (final hours in [0, 4, 14, 23]) {
        await activityBox.clear();
        await configDataSource.setConfigDayStartOffsetHours(hours);
        source.days = {today: 9000};
        await syncNow();
        await credit(true);
        expect(
          await activities.getAllUserActivityByDate(
            today,
            dayStartOffsetHours: hours,
          ),
          hasLength(1),
          reason: 'day starting at $hours:00',
        );
      }
    });
  });

  group('backup', () {
    test('round-trips days and goal, and leaves sync off', () async {
      await book.setGoal(12000);
      await book.putDays({yesterday: 5000, today: 7000});
      final json = (await StepsBackup.read(store)).toJson();
      await book.clear();

      await StepsBackup.fromJson(json).restore(store);

      expect(book.goal, 12000);
      expect(book.days, {yesterday: 5000, today: 7000});
      expect(book.enabled, isFalse);
    });

    test('does not overwrite counts the phone already has', () async {
      await book.putDays({today: 7000});
      await StepsBackup(
        goal: 9000,
        days: {yesterday: 100, today: 1},
      ).restore(store);
      expect(book.days, {yesterday: 100, today: 7000});
    });

    test('refuses a damaged file', () {
      for (final json in [
        <String, dynamic>{},
        {
          'goal': 8000,
          'days': <String, dynamic>{'tegnap': 1},
        },
        {
          'goal': 8000,
          'days': <String, dynamic>{'2026-05-23': -1},
        },
        {'goal': 'sok', 'days': <String, dynamic>{}},
      ]) {
        expect(
          () => StepsBackup.fromJson(json),
          throwsA(anyOf(isA<FormatException>(), isA<TypeError>())),
          reason: '$json',
        );
      }
    });
  });

  test('the goal is kept within bounds', () async {
    await book.setGoal(1);
    expect(book.goal, StepsBook.minGoal);
    await book.setGoal(10000000);
    expect(book.goal, StepsBook.maxGoal);
  });
}
