import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/import_workouts_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/fasting/presentation/bloc/fasting_bloc.dart';
import 'package:opennutritracker/features/home/home_page.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/hu_flow/domain/undo_delete_usecase.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';
import 'package:provider/provider.dart';

/// A bloc whose states the test sends itself.
mixin _Scripted<E, S> on Fake {
  final _states = StreamController<S>.broadcast(sync: true);
  final events = <E>[];
  late S state;

  Stream<S> get stream => _states.stream;
  void add(E event) => events.add(event);
  Future<void> close() async {}
  bool get isClosed => false;
  void show(S next) {
    state = next;
    _states.add(next);
  }
}

class _Home extends Fake
    with _Scripted<HomeEvent, HomeState>
    implements HomeBloc {
  final deleted = <String>[];
  Completer<void>? deletion;

  @override
  Future<void> deleteIntakeItem(IntakeEntity intake) async {
    await deletion?.future;
    deleted.add(intake.id);
  }
}

class _Fasting extends Fake
    with _Scripted<FastingEvent, FastingState>
    implements FastingBloc {}

class _MealDetail extends Fake implements MealDetailBloc {}

class _NoWorkouts extends Fake implements ImportWorkoutsUsecase {
  @override
  Future<int> importIfDue() async => 0;
}

class _NoUndo extends Fake implements UndoDeleteUsecase {
  @override
  Future<void> Function() remember(IntakeEntity intake) => () async {};
}

class _Config extends Fake implements GetConfigUsecase {}

IntakeEntity _intake(String id, IntakeTypeEntity type) => IntakeEntity(
  id: id,
  unit: 'g',
  amount: 100,
  type: type,
  meal: MealEntity(
    code: id,
    name: id,
    url: null,
    mealQuantity: null,
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: 'g',
    servingSize: null,
    nutriments: MealNutrimentsEntity(
      energyKcal100: 100,
      carbohydrates100: 10,
      fat100: 1,
      proteins100: 5,
      sugars100: null,
      saturatedFat100: null,
      fiber100: null,
    ),
    source: MealSourceEntity.custom,
  ),
  dateTime: DateTime(2026, 12, 29, 19),
);

HomeLoadedState _loaded({
  required double supplied,
  required List<String> dinner,
}) => HomeLoadedState(
  showDisclaimerDialog: false,
  totalKcalDaily: 2000,
  totalKcalLeft: 2000 - supplied,
  totalKcalSupplied: supplied,
  totalKcalBurned: 0,
  totalCarbsIntake: supplied / 10,
  totalFatsIntake: 10,
  totalProteinsIntake: 10,
  totalCarbsGoal: 200,
  totalFatsGoal: 70,
  totalProteinsGoal: 100,
  userActivityList: const [],
  breakfastIntakeList: const [],
  lunchIntakeList: const [],
  dinnerIntakeList: [
    for (final id in dinner) _intake(id, IntakeTypeEntity.dinner),
  ],
  snackIntakeList: const [],
  usesImperialUnits: false,
  bodyWeightUnit: BodyWeightUnit.kg,
  userWeightKg: 80,
  breakfastKcalTarget: 600,
  lunchKcalTarget: 800,
  dinnerKcalTarget: 400,
  snackKcalTarget: 200,
  breakfastSharePct: 30,
  lunchSharePct: 40,
  dinnerSharePct: 20,
  snackSharePct: 10,
  userGender: UserGenderEntity.male,
  userCaloriesProfile: null,
  waterMlToday: 0,
  waterGoalMl: 2500,
  waterIntakes: const [],
);

void main() {
  late _Home home;
  late _Fasting fasting;

  setUp(() {
    home = _Home()..state = HomeInitial();
    fasting = _Fasting()..state = const FastingIdle();
    locator
      ..registerSingleton<HomeBloc>(home)
      ..registerSingleton<FastingBloc>(fasting)
      ..registerSingleton<MealDetailBloc>(_MealDetail())
      ..registerSingleton<ImportWorkoutsUsecase>(_NoWorkouts())
      ..registerSingleton<UndoDeleteUsecase>(_NoUndo())
      ..registerSingleton<GetConfigUsecase>(_Config());
  });
  tearDown(locator.reset);

  Future<void> pumpHome(WidgetTester tester) => tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(),
      child: const MaterialApp(
        localizationsDelegates: [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: HomePage()),
      ),
    ),
  );

  double carbsBar(WidgetTester tester) => tester
      .widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator).first,
      )
      .value!;

  testWidgets('Home stays while it reloads, and the numbers move', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(home.events, hasLength(1));

    home.show(_loaded(supplied: 500, dinner: ['Leves']));
    await tester.pumpAndSettle();
    expect(carbsBar(tester), 0.25);
    fasting.events.clear();

    final list = find.byType(Scrollable).first;
    await tester.drag(list, const Offset(0, -150));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(list).position.pixels;
    expect(position, greaterThan(0));
    final ring = tester.state(find.byType(CircularPercentIndicator));

    home.show(HomeLoadingState());
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(CircularPercentIndicator), findsOneWidget);

    home.show(_loaded(supplied: 1000, dinner: ['Leves', 'Kenyér']));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(carbsBar(tester), inExclusiveRange(0.25, 0.5));
    await tester.pumpAndSettle();
    expect(carbsBar(tester), 0.5);
    expect(tester.state<ScrollableState>(list).position.pixels, position);
    expect(tester.state(find.byType(CircularPercentIndicator)), same(ring));
    expect(fasting.events, [const FastingLoadRequested()]);
  });

  testWidgets('a swiped entry is gone before the store has finished', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(tester);
    home.show(_loaded(supplied: 200, dinner: ['Leves', 'Kenyér']));
    await tester.pumpAndSettle();

    home.deletion = Completer();
    await tester.fling(find.text('Leves'), const Offset(-500, 0), 2000);
    await tester.pumpAndSettle();
    expect(home.deleted, isEmpty);
    expect(find.text('Leves'), findsNothing);
    expect(find.textContaining('100 / 400'), findsOneWidget);

    // Something else reloads the page meanwhile: it must not come back.
    home.show(HomeLoadingState());
    home.show(_loaded(supplied: 201, dinner: ['Leves', 'Kenyér']));
    await tester.pump();
    expect(find.text('Leves'), findsNothing);

    home.deletion!.complete();
    await tester.pump();
    expect(home.deleted, ['Leves']);
    home.show(_loaded(supplied: 100, dinner: ['Kenyér']));
    await tester.pump();

    // An undo stores it again.
    home.show(_loaded(supplied: 200, dinner: ['Leves', 'Kenyér']));
    await tester.pump();
    expect(find.text('Leves'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('an entry whose deletion failed comes back', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(tester);
    home.show(_loaded(supplied: 100, dinner: ['Leves']));
    await tester.pumpAndSettle();

    home.deletion = Completer();
    await tester.fling(find.text('Leves'), const Offset(-500, 0), 2000);
    await tester.pumpAndSettle();
    home.deletion!.completeError(StateError('disk full'));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isStateError);
    expect(find.text('Leves'), findsOneWidget);
  });

  testWidgets('a swipe to the right does nothing', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(tester);
    home.show(_loaded(supplied: 100, dinner: ['Leves']));
    await tester.pumpAndSettle();
    await tester.fling(find.text('Leves'), const Offset(500, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text('Leves'), findsOneWidget);
  });
}
