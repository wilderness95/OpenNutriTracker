import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';
import 'package:opennutritracker/features/hu_steps/domain/sync_steps_usecase.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_cubit.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_settings_section.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_widgets.dart';
import 'package:opennutritracker/generated/l10n.dart';

import 'fake_steps.dart';

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);
}

/// Writes the days straight into the store; what the real one reads and
/// credits is covered in sync_steps_usecase_test.
class _Sync extends Fake implements SyncStepsUsecase {
  final StepsStore store;
  final Map<DateTime, int> days;
  Object? error;
  bool budgetChanged = false;

  _Sync(this.store, this.days);

  @override
  Future<bool> syncIfDue({required String creditLabel}) async => false;

  @override
  Future<bool> syncNow({required String creditLabel}) async {
    if (error != null) throw error!;
    await (await store.open()).putDays(days);
    return budgetChanged;
  }

  @override
  Future<bool> setSource(
    String? packageName, {
    required String creditLabel,
  }) async {
    await (await store.open()).setSource(packageName);
    return false;
  }

  @override
  Future<bool> setCreditEnabled(
    bool enabled, {
    required String creditLabel,
  }) async {
    await (await store.open()).setCreditSince(enabled ? DateTime(2026) : null);
    return true;
  }
}

Finder _byIdentifier(String identifier) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.identifier == identifier,
);

void main() {
  final today = DateTime(2026, 5, 23);
  late StepsHiveProvider provider;
  late FakeStepsSource source;
  late _Sync sync;
  late StepsStore store;
  late StepsBook book;
  late StepsCubit cubit;
  late int budgetReloads;

  setUp(() async {
    DayBoundaryCalc.clock = () => DateTime(2026, 5, 23, 18);
    Hive.init('.');
    provider = StepsHiveProvider();
    store = StepsStore(provider);
    book = await store.open();
    await book.clear();
    source = FakeStepsSource();
    sync = _Sync(store, {today: 6431});
    budgetReloads = 0;
    cubit = StepsCubit(
      source,
      store,
      sync,
      _Config(),
      provider,
      () => budgetReloads++,
    );
    locator.registerSingleton<StepsCubit>(cubit);
  });

  tearDown(() async {
    DayBoundaryCalc.clock = DateTime.now;
    await cubit.close();
    await locator.reset();
    await Hive.close();
    await Hive.deleteFromDisk();
  });

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      locale: const Locale('hu'),
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.supportedLocales,
      home: Scaffold(body: ListView(children: [child])),
    ),
  );

  /// Box writes touch the disk, which only runs outside the fake clock.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('home shows no steps until sync is on, then steps and goal', (
    tester,
  ) async {
    await pump(tester, const QuickStepsWidget());
    expect(_byIdentifier('home-steps-chip'), findsNothing);

    await tester.runAsync(cubit.enable);
    await tester.pump();
    expect(find.text('6\u00a0431 / 8\u00a0000 lépés'), findsOneWidget);
  });

  testWidgets('the diary shows only days with a record', (tester) async {
    await tester.runAsync(cubit.enable);
    await pump(tester, StepsDayCard(day: today));
    expect(find.text('6\u00a0431 / 8\u00a0000 lépés'), findsOneWidget);
    await pump(tester, StepsDayCard(day: DateTime(2026, 5, 1)));
    expect(find.text('Lépések'), findsNothing);
  });

  testWidgets('screens pumped without the step counter show nothing', (
    tester,
  ) async {
    await locator.unregister<StepsCubit>();
    await pump(
      tester,
      Column(
        children: [
          const QuickStepsWidget(),
          StepsDayCard(day: today),
          const StepsTrendCard(rangeDays: 7),
          const StepsSettingsSection(isAvailable: true),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(Text), findsNothing);
  });

  group('settings', () {
    testWidgets('explain first, then ask for the permission', (tester) async {
      await pump(tester, const StepsSettingsSection(isAvailable: true));
      await settle(tester);
      await tester.tap(_byIdentifier('health-sync-steps'));
      await settle(tester);
      expect(source.permissionRequests, 0);

      await tester.tap(find.text('MÉGSE'));
      await settle(tester);
      expect(source.permissionRequests, 0);
      expect(cubit.state.enabled, isFalse);

      await tester.tap(_byIdentifier('health-sync-steps'));
      await settle(tester);
      await tester.tap(find.text('Tovább'));
      await settle(tester);
      expect(source.permissionRequests, 1);
      expect(cubit.state.enabled, isTrue);
      expect(find.text('Ma: 6\u00a0431 lépés'), findsOneWidget);
    });

    testWidgets('stay off when the permission is refused', (tester) async {
      source.granted = false;
      await pump(tester, const StepsSettingsSection(isAvailable: true));
      await settle(tester);
      await tester.tap(_byIdentifier('health-sync-steps'));
      await settle(tester);
      await tester.tap(find.text('Tovább'));
      await settle(tester);
      expect(cubit.state.enabled, isFalse);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('ask for the source when a watch app is around', (
      tester,
    ) async {
      source.sources = const [
        StepSource('com.android.healthconnect.phone.abc', stepsToday: 5004),
        StepSource('com.example.watch', label: 'OHealth', stepsToday: 9012),
      ];
      await pump(tester, const StepsSettingsSection(isAvailable: true));
      await settle(tester);
      await tester.tap(_byIdentifier('health-sync-steps'));
      await settle(tester);
      await tester.tap(find.text('Tovább'));
      await settle(tester);
      expect(find.text('Ez a telefon\nMa: 5\u00a0004 lépés'), findsOneWidget);

      await tester.tap(find.text('OHealth\nMa: 9\u00a0012 lépés'));
      await settle(tester);
      expect(book.source, 'com.example.watch');
      expect(find.text('OHealth'), findsOneWidget);

      // Silent for a week: still listed, and automatic is one tap away.
      source.sources = const [];
      await tester.tap(_byIdentifier('health-sync-steps-source'));
      await settle(tester);
      expect(_byIdentifier('steps-source-com-example-watch'), findsOneWidget);
      await tester.tap(_byIdentifier('steps-source-automatic'));
      await settle(tester);
      expect(book.source, isNull);
    });

    testWidgets('do not ask when only the phone counts', (tester) async {
      source.sources = const [StepSource('android', stepsToday: 5004)];
      await pump(tester, const StepsSettingsSection(isAvailable: true));
      await settle(tester);
      await tester.tap(_byIdentifier('health-sync-steps'));
      await settle(tester);
      await tester.tap(find.text('Tovább'));
      await settle(tester);
      expect(cubit.state.enabled, isTrue);
      expect(find.byType(SimpleDialog), findsNothing);
    });

    testWidgets('report a failed sync', (tester) async {
      await tester.runAsync(cubit.enable);
      sync.error = StateError('gone');
      await pump(tester, const StepsSettingsSection(isAvailable: true));
      await settle(tester);
      await tester.tap(_byIdentifier('health-sync-steps-now'));
      await settle(tester);
      expect(
        find.text(
          'Nem sikerült olvasni a Health Connectet. Próbálja újra később.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('change the goal, within bounds only', (tester) async {
      await tester.runAsync(cubit.enable);
      await pump(tester, const StepsSettingsSection(isAvailable: true));
      await settle(tester);
      await tester.tap(_byIdentifier('health-sync-steps-goal'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), '12');
      await tester.pump();
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(cubit.state.goal, StepsBook.defaultGoal);

      await tester.enterText(find.byType(TextField), '12000');
      await tester.pump();
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(cubit.state.goal, 12000);
    });

    testWidgets('cannot be switched on without Health Connect', (tester) async {
      await pump(tester, const StepsSettingsSection(isAvailable: false));
      await settle(tester);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNull,
      );
    });
  });

  test('the calorie screens reload only when the budget changed', () async {
    await cubit.enable();
    expect(budgetReloads, 0);
    await cubit.setCreditEnabled(true);
    expect(budgetReloads, 1);
    expect(cubit.state.creditEnabled, isTrue);
  });

  test('switching sync off also ends the credit, and keeps the days', () async {
    await cubit.enable();
    await cubit.setCreditEnabled(true);
    await cubit.disable();
    expect(cubit.state.enabled, isFalse);
    expect(cubit.state.creditEnabled, isFalse);
    expect(cubit.state.days, {today: 6431});
  });

  test('a restored backup and a full deletion show up at once', () async {
    var next = cubit.stream.first;
    await store.restore(goal: 9000, days: {today: 100});
    expect((await next).stepsToday, 100);

    next = cubit.stream.first;
    await store.clear();
    expect((await next).days, isEmpty);
    expect(cubit.state.goal, StepsBook.defaultGoal);
  });

  test("another profile's steps disappear with the profile switch", () async {
    await cubit.enable();
    final next = cubit.stream.first;
    provider.switchTo('profile-b');
    expect((await next).days, isEmpty);
    expect(cubit.state.enabled, isFalse);
  });
}
