import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/add_meal/util/meal_relevance_ranker.dart';
import 'package:opennutritracker/features/hu_food/data/hu_products_repository.dart';
import 'package:opennutritracker/features/hu_food/data/product_catalog_store.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:opennutritracker/features/hu_food/domain/product_catalog.dart';
import 'package:opennutritracker/features/hu_food/presentation/product_catalog_tile.dart';
import 'package:opennutritracker/features/scanner/domain/usecase/search_product_by_barcode_usecase.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../helpers/fake_favourites.dart';
import 'catalog_fixture.dart';

final _catalog = ProductCatalog.decode(
  catalogBytes([
    product('20000001', 'Tejfölös chips'),
    product('5990000000001', 'Tejföl 20%', brand: 'Mizo'),
  ]),
);

class _Products extends Fake implements HuProductsRepository {
  bool applies = true;

  @override
  Future<List<MealEntity>?> searchOnPhone(String searchString) async =>
      applies ? _catalog.search(searchString) : null;

  /// The phone's matches, then what only the network has.
  @override
  Future<List<MealEntity>> getOFFProductsByString(String searchString) async =>
      [..._catalog.search(searchString), ..._online.search(searchString)];

  @override
  Future<MealEntity?> getLocalProduct(String barcode) async =>
      _catalog.byBarcode(barcode);
}

final _online = ProductCatalog.decode(
  catalogBytes([product('5990000000002', 'Tejföl', brand: 'Riska')]),
);

class _NoCustomMeals extends Fake implements CustomMealDataSource {
  @override
  List<MealDBO> getAllCustomMeals() => [];
}

class _EmptyCache extends Fake implements RemoteSearchCacheDataSource {
  @override
  MealDBO? getDetailedByBarcode(String barcode) => null;
}

class _Cache extends Fake implements RemoteSearchCacheDataSource {
  final List<MealDBO> meals;

  _Cache(this.meals);

  @override
  List<MealDBO> getAllByMostRecentlyTouched() => meals;

  @override
  Future<void> cacheFromSearch(Iterable<MealDBO> meals) async {}
}

class _NoIntakes extends Fake implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => const [];
}

class _NoRecipes extends Fake implements RecipeDataSource {
  @override
  List<RecipeDBO> getAllRecipes() => const [];
}

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);
}

class _Store extends Fake implements ProductCatalogStore {
  Future<bool> Function() onUpdate = () async => true;

  @override
  Future<ProductCatalog> load() async => _catalog;

  @override
  Future<bool> update() => onUpdate();
}

void main() {
  test('a scan finds the product on the phone and asks nobody', () async {
    final favourites = FakeFavourites();
    addTearDown(favourites.dispose);
    final scan = SearchProductByBarcodeUseCase(
      _Products(),
      _NoCustomMeals(),
      _EmptyCache(),
      favourites.toggle,
    );
    // The fake repository throws on any request.
    final meal = await scan.searchProductByBarcode('5990000000001');
    expect(meal.name, 'Tejföl 20%');
    expect(meal.detailed, isFalse, reason: 'its page fetches the full record');
  });

  group('a search answered by the phone first', () {
    final products = _Products();
    final cached = MealDBO.fromMealEntity(
      ProductCatalog.decode(
        catalogBytes([product('4000000000003', 'Tejföl Berlin')]),
      ).search('tejfol').single,
    );
    final search = SearchProductsUseCase(
      products,
      _NoIntakes(),
      _NoCustomMeals(),
      _Cache([cached]),
      _NoRecipes(),
      _Config(),
    );
    List<String?> names(SearchProductsResult? r) => [
      for (final meal in r!.meals) meal.name,
    ];

    tearDown(FoodCountry.reset);

    test('opens the full answer with the same rows', () async {
      final first = names(await search.searchProductsOnPhone('tejf'));
      final full = names(await search.searchOFFProductsByString('tejf'));
      expect(first, ['Tejföl 20%', 'Tejfölös chips', 'Tejföl Berlin']);
      expect(full, ['Tejföl 20%', 'Tejfölös chips', 'Tejföl', 'Tejföl Berlin']);
    });

    test('keeps to Hungarian products when asked to', () async {
      FoodCountry.apply(selected: 'HU', onlyLocal: true);
      expect(names(await search.searchProductsOnPhone('tejf')), [
        'Tejföl 20%',
        'Tejfölös chips',
      ]);
    });

    test('finds nothing without calling that an empty source', () async {
      final none = await search.searchProductsOnPhone('quinoa');
      expect(none!.meals, isEmpty);
      expect(none.remoteSourceEmpty, isFalse);
    });

    test('is not there outside Hungary', () async {
      products.applies = false;
      addTearDown(() => products.applies = true);
      expect(await search.searchProductsOnPhone('tejf'), isNull);
    });
  });

  test('the merged list ranks by words, accents or not', () {
    final names = [
      for (final meal in mergeAndRankMeals(
        _catalog.search('tejf'),
        const [],
        'tejfol 20',
      ))
        meal.name,
    ];
    expect(names, ['Tejföl 20%', 'Tejfölös chips']);
  });

  testWidgets('the settings row shows the list and updates it', (tester) async {
    final store = _Store();
    locator.registerSingleton<ProductCatalogStore>(store);
    addTearDown(locator.reset);
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('hu'),
        localizationsDelegates: [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: ProductCatalogTile()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('2 termék, 2026. dec. 29.'), findsOneWidget);

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.text('A terméklista frissült.'), findsOneWidget);

    store.onUpdate = () => throw const SocketException('offline');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nem sikerült letölteni'), findsOneWidget);
  });
}
