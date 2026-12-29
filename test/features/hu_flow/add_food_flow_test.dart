import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_activity/presentation/add_activity_screen.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/add_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/food_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/products_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/recent_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/search_debounce.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_item_card.dart';
import 'package:opennutritracker/features/hu_flow/presentation/add_button.dart';
import 'package:opennutritracker/features/hu_flow/presentation/searching_online_row.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../helpers/fake_favourites.dart';
import '../../helpers/test_l10n.dart';

class _Config extends Fake implements GetConfigUsecase {
  Map<String, int>? shares;

  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    mealKcalSharesPct:
        shares ??
        const {'breakfast': 30, 'lunch': 40, 'dinner': 20, 'snack': 10},
  );
}

class _NoIntakes extends Fake implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => const [];
}

MealEntity _meal(
  String name, {
  MealSourceEntity source = MealSourceEntity.off,
}) => MealEntity(
  code: name,
  name: name,
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: source,
);

SearchProductsResult _result(
  Iterable<MealEntity> meals, {
  bool failed = false,
}) => SearchProductsResult(
  meals: meals.toList(),
  remoteSourceEmpty: meals.isEmpty,
  remoteSourceFailed: failed,
);

class _Search extends Fake implements SearchProductsUseCase {
  static const _phone = ['Tejföl 20%', 'Tejföl 12%', 'Tejfölös chips'];
  // Late: a widget test only drives what was created inside it.
  late final products = Completer<SearchProductsResult>();
  late final foods = Completer<SearchProductsResult>();

  @override
  Future<SearchProductsResult?> searchProductsOnPhone(String query) async =>
      _result([
        for (final name in _phone)
          if (name.toLowerCase().contains(query.trim())) _meal(name),
      ]);

  @override
  Future<SearchProductsResult> searchOFFProductsByString(
    String query, {
    bool skipRemote = false,
  }) => products.future;

  @override
  Future<SearchProductsResult> searchFDCFoodByString(
    String query, {
    bool skipRemote = false,
    bool forResolution = false,
  }) => foods.future;
}

void main() {
  late _Search search;
  late _Config config;
  late FakeFavourites favourites;
  final opened = <RouteSettings>[];

  setUp(() {
    opened.clear();
    search = _Search();
    config = _Config();
    favourites = FakeFavourites();
    locator
      ..registerSingleton<GetConfigUsecase>(config)
      ..registerFactory<AddMealBloc>(() => AddMealBloc(config))
      ..registerFactory<ProductsBloc>(
        () => ProductsBloc(
          search,
          config,
          searchOnPhone: search.searchProductsOnPhone,
        ),
      )
      ..registerFactory<FoodBloc>(() => FoodBloc(search, config))
      ..registerFactory<RecentMealBloc>(
        () => RecentMealBloc(_NoIntakes(), config),
      )
      ..registerFactory<FavouriteMealBloc>(
        () => FavouriteMealBloc(favourites.get, config),
      )
      ..registerFactory<FavouriteToggleBloc>(
        () => FavouriteToggleBloc(favourites.get, favourites.toggle),
      );
  });
  tearDown(() async {
    await locator.reset();
    await favourites.dispose();
  });

  Future<void> pumpApp(WidgetTester tester, {VoidCallback? onLongPress}) =>
      tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            floatingActionButton: AddButton(onLongPress: onLongPress ?? () {}),
          ),
          onGenerateRoute: (settings) {
            opened.add(settings);
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => settings.name == NavigationOptions.addMealRoute
                  ? const AddMealScreen()
                  : const Scaffold(body: Text('elsewhere')),
            );
          },
        ),
      );

  Future<void> openSearch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byType(AddMealScreen), findsOneWidget);
  }

  List<String?> rows(WidgetTester tester) => [
    for (final card in tester.widgetList<MealItemCard>(
      find.byType(MealItemCard),
    ))
      card.mealEntity.name,
  ];

  testWidgets('+ opens the search for one of the meals in use', (tester) async {
    config.shares = const {
      'breakfast': 0,
      'lunch': 0,
      'dinner': 100,
      'snack': 0,
    };
    await openSearch(tester);
    final args = opened.single.arguments! as AddMealScreenArguments;
    expect(args.mealType, AddMealType.dinnerType);
    expect(DateTime.now().difference(args.day).inMinutes, 0);
    expect(find.text(l10nEn.dinnerLabel), findsOneWidget);
  });

  testWidgets('a long press on + opens the sheet instead', (tester) async {
    var sheets = 0;
    await pumpApp(tester, onLongPress: () => sheets++);
    await tester.longPress(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(sheets, 1);
    expect(opened, isEmpty);
  });

  testWidgets('the title changes the meal, for good', (tester) async {
    config.shares = const {
      'breakfast': 0,
      'lunch': 0,
      'dinner': 100,
      'snack': 0,
    };
    await openSearch(tester);
    await tester.tap(find.text(l10nEn.dinnerLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10nEn.snackLabel));
    await tester.pumpAndSettle();
    expect(find.text(l10nEn.snackLabel), findsOneWidget);

    // Rotating the phone or changing the font rebuilds from the arguments.
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpAndSettle();
    expect(find.text(l10nEn.snackLabel), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'tejf');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    final card = tester.widget<MealItemCard>(find.byType(MealItemCard).first);
    expect(card.addMealType, AddMealType.snackType);
    await tester.pump(searchDebounceDuration);
  });

  testWidgets('the title leads to activities as well', (tester) async {
    await openSearch(tester);
    await tester.tap(find.byIcon(Icons.arrow_drop_down_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10nEn.activityLabel));
    await tester.pumpAndSettle();
    expect(opened.last.name, NavigationOptions.addActivityRoute);
    expect(opened.last.arguments, isA<AddActivityScreenArguments>());
  });

  testWidgets('phone rows show at once; the rest joins below them', (
    tester,
  ) async {
    await openSearch(tester);
    final field = find.byType(TextField).first;
    await tester.enterText(field, 'tejf');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    final first = rows(tester);
    expect(first, unorderedEquals(_Search._phone));
    expect(find.byType(SearchingOnlineRow), findsOneWidget);

    // Between two keystrokes the rows stay.
    await tester.enterText(field, 'tejfö');
    await tester.pump();
    expect(rows(tester), hasLength(3));
    await tester.pump(const Duration(milliseconds: 10));
    expect(rows(tester), first);

    await tester.pump(searchDebounceDuration);
    search.foods.complete(
      _result([_meal('Tejfö', source: MealSourceEntity.fdc)]),
    );
    await tester.pump();
    await tester.pump();
    expect(rows(tester), [...first, 'Tejfö']);
    expect(find.byType(SearchingOnlineRow), findsOneWidget);

    search.products.complete(
      _result([
        for (final name in _Search._phone) _meal(name),
        _meal('Tejfö A'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(rows(tester), [...first, 'Tejfö', 'Tejfö A']);
    expect(find.byType(SearchingOnlineRow), findsNothing);
  });

  testWidgets('without the network the phone rows stay and it is said', (
    tester,
  ) async {
    await openSearch(tester);
    await tester.enterText(find.byType(TextField).first, 'tejf');
    search.products.complete(
      _result([for (final name in _Search._phone) _meal(name)]),
    );
    search.foods.complete(_result(const [], failed: true));
    await tester.pumpAndSettle();
    expect(rows(tester), hasLength(3));
    expect(find.text(l10nEn.partialResultsNotice), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(l10nEn.partialResultsNotice)).dy,
      greaterThan(tester.getBottomLeft(find.byType(MealItemCard).last).dy),
    );
  });
}
