import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/fasting/presentation/bloc/fasting_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/hu_home/domain/home_extras.dart';
import 'package:opennutritracker/features/hu_home/presentation/day_section_screen.dart';
import 'package:opennutritracker/features/hu_home/presentation/hu_home_page.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_cubit.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';

import 'fake_home.dart';

void main() {
  late HomeFakes fakes;
  late List<DateTime> openedDays;
  late List<RouteSettings> pushed;

  setUp(() {
    fakes = HomeFakes()..register();
    openedDays = [];
    pushed = [];
  });
  tearDown(locator.reset);

  Future<void> pump(WidgetTester tester) => pumpHome(
    tester,
    Scaffold(body: HuHomePage(onDayTapped: openedDays.add)),
    pushed: pushed,
  );

  double carbsBar(WidgetTester tester) => tester
      .widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator).first,
      )
      .value!;

  final ring = find.descendant(
    of: byIdentifier('home-kcal-gauge'),
    matching: find.byType(CircularPercentIndicator),
  );

  testWidgets('stays while it reloads, and the numbers move', (tester) async {
    await pump(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump();
    expect(fakes.home.events, [const LoadItemsEvent()]);

    fakes.home.show(loadedHome(supplied: 500, dinner: ['Leves']));
    await tester.pumpAndSettle();
    expect(carbsBar(tester), 0.25);
    fakes.fasting.events.clear();

    final list = find.byType(Scrollable).first;
    await tester.drag(list, const Offset(0, -80));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(list).position.pixels;
    expect(position, greaterThan(0));
    final ringBefore = tester.state(ring);

    fakes.home.show(HomeLoadingState());
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(ring, findsOneWidget);

    fakes.home.show(loadedHome(supplied: 1000, dinner: ['Leves', 'Kenyér']));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(carbsBar(tester), inExclusiveRange(0.25, 0.5));
    await tester.pumpAndSettle();
    expect(carbsBar(tester), 0.5);
    expect(tester.state<ScrollableState>(list).position.pixels, position);
    expect(tester.state(ring), same(ringBefore));
    expect(fakes.fasting.events, everyElement(const FastingLoadRequested()));
  });

  testWidgets('shows the week and the streak, and opens a day', (tester) async {
    useTallScreen(tester);
    fakes.home.state = loadedHome(supplied: 1000);
    fakes.extras.extras = HomeExtras(
      days: {
        DateTime(2026, 12, 28): (eaten: 1500, goal: 2000),
        DateTime(2026, 12, 27): (eaten: 2600, goal: 2000),
      },
      streak: 12,
    );
    await pump(tester);
    await tester.pumpAndSettle();
    expect(fakes.extras.asked.toSet(), {DateTime(2026, 12, 29)});
    expect(find.text('12 nap'), findsOneWidget);
    expect(find.text('december 29., kedd'), findsOneWidget);

    CircularPercentIndicator day(int back) => tester.widget(
      find.descendant(
        of: byIdentifier('home-week-day-$back'),
        matching: find.byType(CircularPercentIndicator),
      ),
    );
    expect(day(0).percent, 0.5);
    expect(day(1).percent, 0.75);
    expect(day(2).percent, 1);
    expect(day(2).progressColor, isNot(day(1).progressColor));
    expect(day(6).percent, 0);

    await tester.tap(byIdentifier('home-week-day-2'));
    expect(openedDays, [DateTime(2026, 12, 27)]);

    // A change made in the Diary reaches the strip.
    final asked = fakes.extras.asked.length;
    fakes.extras.extras = const HomeExtras(streak: 1);
    fakes.diary.show(const DiaryLoadedState({}, false));
    await tester.pumpAndSettle();
    expect(fakes.extras.asked.length, asked + 1);
    expect(day(1).percent, 0);
    expect(find.text('1 nap'), findsNothing);
  });

  testWidgets('today is shown even if the last days cannot be read', (
    tester,
  ) async {
    fakes.home.state = loadedHome();
    fakes.extras.error = StateError('box closed');
    await pump(tester);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(ring, findsOneWidget);
  });

  testWidgets('steps, water and weight each show their goal', (tester) async {
    useTallScreen(tester);
    fakes.home.state = loadedHome();
    fakes.extras.extras = const HomeExtras(targetWeightKg: 78);
    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('6\u00a0842'), findsOneWidget);
    expect(find.text('cél: 8\u00a0000'), findsOneWidget);
    expect(find.text('1,25 l'), findsOneWidget);
    expect(find.text('cél: 2,5 l'), findsOneWidget);
    expect(find.text('82,4 kg'), findsOneWidget);
    expect(find.text('cél: 78 kg'), findsOneWidget);

    fakes.steps.show(
      StepsState(
        enabled: false,
        goal: 8000,
        today: DateTime(2026, 12, 29),
        days: const {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bekapcsolás'), findsOneWidget);
    await tester.tap(byIdentifier('home-steps-chip'));
    expect(pushed.single.name, NavigationOptions.healthSyncRoute);
  });

  testWidgets('a meal row adds while empty, and opens once it has food', (
    tester,
  ) async {
    useTallScreen(tester);
    // 250 left: more than the snack's share, less than the lunch's.
    fakes.home.state = loadedHome(supplied: 1750, dinner: ['Leves', 'Kenyér']);
    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('Leves, Kenyér'), findsOneWidget);
    expect(find.text('200 kcal'), findsOneWidget);
    expect(find.text('Még kb. 250 kcal fér bele'), findsNWidgets(2));
    expect(find.text('Még kb. 200 kcal fér bele'), findsOneWidget);
    expect(byIdentifier('home-activities'), findsNothing);

    await tester.tap(byIdentifier('home-meal-lunch'));
    final arguments = pushed.single.arguments! as AddMealScreenArguments;
    expect(pushed.single.name, NavigationOptions.addMealRoute);
    expect(arguments.mealType, AddMealType.lunchType);
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(byIdentifier('home-meal-dinner-add'));
    expect(pushed, hasLength(2));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Leves, Kenyér'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MealOfDayScreen>(find.byType(MealOfDayScreen)).type,
      IntakeTypeEntity.dinner,
    );
  });

  testWidgets('a meal opted out of shows only while it has food', (
    tester,
  ) async {
    useTallScreen(tester);
    fakes.home.state = loadedHome(snackSharePct: 0, supplied: 2100);
    await pump(tester);
    await tester.pumpAndSettle();
    expect(byIdentifier('home-meal-snack'), findsNothing);
    // Nothing is left of the day, so nothing fits in.
    expect(find.textContaining('fér bele'), findsNothing);

    fakes.home.show(
      loadedHome(snackSharePct: 0, snack: ['Alma'], showActivityTracking: true),
    );
    await tester.pumpAndSettle();
    expect(byIdentifier('home-meal-snack'), findsOneWidget);
    expect(byIdentifier('home-activities'), findsOneWidget);
  });

  testWidgets('asks for the disclaimer once', (tester) async {
    fakes.home.state = loadedHome(showDisclaimerDialog: true);
    await pump(tester);
    await tester.pumpAndSettle();
    fakes.home.show(loadedHome(showDisclaimerDialog: true, supplied: 1));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.byType(TextButton).last);
    await tester.pumpAndSettle();
    expect(fakes.home.disclaimerAccepted, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    fakes.home.state = loadedHome(
      goal: 2000,
      supplied: 2600,
      dinner: ['Töltött káposzta füstölt csülökkel'],
      showActivityTracking: true,
    );
    fakes.extras.extras = const HomeExtras(streak: 365, targetWeightKg: 78);
    await pump(tester);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('coming back to the app loads the day again', (tester) async {
    fakes.home.state = loadedHome();
    await pump(tester);
    await tester.pumpAndSettle();
    expect(fakes.home.events, isEmpty);
    final refreshes = fakes.steps.refreshes;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(fakes.home.events, [const LoadItemsEvent()]);
    expect(fakes.steps.refreshes, refreshes + 1);
  });
}
