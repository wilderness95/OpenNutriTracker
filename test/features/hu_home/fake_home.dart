import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/import_workouts_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/fasting/presentation/bloc/fasting_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/hu_flow/domain/undo_delete_usecase.dart';
import 'package:opennutritracker/features/hu_home/domain/home_extras.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_cubit.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// A bloc whose states the test sends itself.
mixin Scripted<E, S> on Fake {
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

class FakeHome extends Fake
    with Scripted<HomeEvent, HomeState>
    implements HomeBloc {
  @override
  DateTime currentDay = DateTime(2026, 12, 29, 20);
  final deleted = <String>[];
  final deletedActivities = <String>[];
  bool? disclaimerAccepted;
  Completer<void>? deletion;

  @override
  Future<void> deleteIntakeItem(IntakeEntity intake) async {
    await deletion?.future;
    deleted.add(intake.id);
  }

  @override
  Future<void> deleteUserActivityItem(UserActivityEntity activity) async =>
      deletedActivities.add(activity.id);

  @override
  void saveConfigData(bool acceptedDisclaimer) =>
      disclaimerAccepted = acceptedDisclaimer;
}

class FakeFasting extends Fake
    with Scripted<FastingEvent, FastingState>
    implements FastingBloc {}

class FakeDiary extends Fake
    with Scripted<DiaryEvent, DiaryState>
    implements DiaryBloc {}

class FakeCalendarDay extends Fake
    with Scripted<CalendarDayEvent, CalendarDayState>
    implements CalendarDayBloc {}

class FakeSteps extends Fake
    with Scripted<Object, StepsState>
    implements StepsCubit {
  int refreshes = 0;

  @override
  Future<void> refresh() async => refreshes++;
}

class FakeMealDetail extends Fake implements MealDetailBloc {
  final added = <(String, IntakeTypeEntity)>[];

  @override
  Future<void> addIntake(
    BuildContext context,
    String unit,
    String amountText,
    IntakeTypeEntity type,
    MealEntity meal,
    DateTime day,
  ) async => added.add((meal.name!, type));
}

class FakeExtras extends Fake implements GetHomeExtrasUsecase {
  HomeExtras extras = const HomeExtras();
  Object? error;
  final asked = <DateTime>[];

  @override
  Future<HomeExtras> call(DateTime today) async {
    asked.add(today);
    if (error != null) throw error!;
    return extras;
  }
}

class _NoWorkouts extends Fake implements ImportWorkoutsUsecase {
  @override
  Future<int> importIfDue() async => 0;
}

class _NoUndo extends Fake implements UndoDeleteUsecase {
  @override
  Future<void> Function() remember(IntakeEntity intake) => () async {};
}

class _Config extends Fake implements GetConfigUsecase {}

/// 100 kcal of [name].
IntakeEntity intakeOf(String name, IntakeTypeEntity type) => IntakeEntity(
  id: name,
  unit: 'g',
  amount: 100,
  type: type,
  meal: MealEntity(
    code: name,
    name: name,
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

HomeLoadedState loadedHome({
  double goal = 2000,
  double supplied = 0,
  List<String> dinner = const [],
  List<String> snack = const [],
  int snackSharePct = 10,
  List<UserActivityEntity> activities = const [],
  bool showActivityTracking = false,
  bool showDisclaimerDialog = false,
}) => HomeLoadedState(
  showDisclaimerDialog: showDisclaimerDialog,
  totalKcalDaily: goal,
  totalKcalLeft: goal - supplied,
  totalKcalSupplied: supplied,
  totalKcalBurned: 0,
  totalCarbsIntake: supplied / 10,
  totalFatsIntake: 10,
  totalProteinsIntake: 10,
  totalCarbsGoal: 200,
  totalFatsGoal: 70,
  totalProteinsGoal: 100,
  userActivityList: activities,
  breakfastIntakeList: const [],
  lunchIntakeList: const [],
  dinnerIntakeList: [
    for (final name in dinner) intakeOf(name, IntakeTypeEntity.dinner),
  ],
  snackIntakeList: [
    for (final name in snack) intakeOf(name, IntakeTypeEntity.snack),
  ],
  usesImperialUnits: false,
  bodyWeightUnit: BodyWeightUnit.kg,
  userWeightKg: 82.4,
  showActivityTracking: showActivityTracking,
  breakfastKcalTarget: 600,
  lunchKcalTarget: 800,
  dinnerKcalTarget: 400,
  snackKcalTarget: 200,
  breakfastSharePct: 30,
  lunchSharePct: 40,
  dinnerSharePct: 20,
  snackSharePct: snackSharePct,
  userGender: UserGenderEntity.male,
  userCaloriesProfile: null,
  waterMlToday: 1250,
  waterGoalMl: 2500,
  waterIntakes: const [],
);

/// Everything Home reaches for, in the locator.
class HomeFakes {
  final home = FakeHome()..state = HomeInitial();
  final fasting = FakeFasting()..state = const FastingIdle();
  final diary = FakeDiary();
  final steps = FakeSteps();
  final mealDetail = FakeMealDetail();
  final extras = FakeExtras();

  void register() {
    steps.state = StepsState(
      enabled: true,
      goal: 8000,
      today: DateTime(2026, 12, 29),
      days: {DateTime(2026, 12, 29): 6842},
    );
    locator
      ..registerSingleton<HomeBloc>(home)
      ..registerSingleton<FastingBloc>(fasting)
      ..registerSingleton<DiaryBloc>(diary)
      ..registerSingleton<CalendarDayBloc>(FakeCalendarDay())
      ..registerSingleton<StepsCubit>(steps)
      ..registerSingleton<MealDetailBloc>(mealDetail)
      ..registerSingleton<GetHomeExtrasUsecase>(extras)
      ..registerSingleton<ImportWorkoutsUsecase>(_NoWorkouts())
      ..registerSingleton<UndoDeleteUsecase>(_NoUndo())
      ..registerSingleton<GetConfigUsecase>(_Config());
  }
}

/// The named routes that were pushed land in [pushed].
Future<void> pumpHome(
  WidgetTester tester,
  Widget page, {
  List<RouteSettings>? pushed,
}) => tester.pumpWidget(
  ChangeNotifierProvider(
    create: (_) => EnergyUnitProvider(),
    child: MaterialApp(
      locale: const Locale('hu'),
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.supportedLocales,
      onGenerateRoute: (settings) {
        pushed?.add(settings);
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const Scaffold(body: Text('elsewhere')),
        );
      },
      home: page,
    ),
  ),
);

/// Room for everything, so that nothing has to be scrolled to.
void useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder byIdentifier(String identifier) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.identifier == identifier,
);
