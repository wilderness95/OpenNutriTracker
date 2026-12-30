import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/off_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/sp_food_data_source.dart';
import 'package:opennutritracker/features/hu_food/data/hu_products_repository.dart';
import 'package:opennutritracker/features/hu_food/data/product_catalog_store.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:opennutritracker/features/hu_food/domain/product_catalog.dart';
import 'package:opennutritracker/features/hu_food/domain/weighed_barcode.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
import 'package:opennutritracker/features/scanner/domain/usecase/search_product_by_barcode_usecase.dart';
import 'package:opennutritracker/features/scanner/presentation/scanner_bloc.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';

import '../../helpers/fake_favourites.dart';
import 'catalog_fixture.dart';

/// Two packages of one salmon fillet, as they are on Open Food Facts.
const _salmon720 = '2889366007209';
const _salmon850 = '2889366008503';

/// A third one, which is not.
const _salmon500 = '2889366005007';

final _catalog = ProductCatalog.decode(
  catalogBytes([
    product('2889365007200', 'Másik hal'),
    product(_salmon720, 'Lazacfilé'),
    product(_salmon850, 'Lazacfilé bőrrel', scans: 9),
    product('2889367007208', 'Harmadik hal'),
  ]),
);

class _Store extends Fake implements ProductCatalogStore {
  @override
  Future<ProductCatalog> load() async => _catalog;
}

class _Off extends Fake implements OFFDataSource {}

class _Foods extends Fake implements SpFoodDataSource {}

class _CustomMeals extends Fake implements CustomMealDataSource {
  final List<MealDBO> meals;

  _CustomMeals(this.meals);

  @override
  List<MealDBO> getAllCustomMeals() => meals;
}

class _EmptyCache extends Fake implements RemoteSearchCacheDataSource {
  @override
  MealDBO? getDetailedByBarcode(String barcode) => null;
}

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);
}

void main() {
  setUp(() => FoodCountry.apply(selected: 'HU', onlyLocal: false));
  tearDown(FoodCountry.reset);

  SearchProductByBarcodeUseCase scan({List<MealDBO> saved = const []}) {
    final favourites = FakeFavourites();
    addTearDown(favourites.dispose);
    return SearchProductByBarcodeUseCase(
      HuProductsRepository(_Off(), _Foods(), _Store()),
      _CustomMeals(saved),
      _EmptyCache(),
      favourites.toggle,
    );
  }

  test('reads the product and the grams', () {
    final barcode = WeighedBarcode.parse(_salmon720)!;
    expect(barcode.product, '2889366');
    expect(barcode.grams, 720);
    expect(barcode.isOn(_salmon850), isTrue);
    expect(barcode.isOn('2889367007208'), isFalse);
    expect(barcode.isOn(null), isFalse);
  });

  test("a bakery's price is not taken for a weight", () {
    final roll = WeighedBarcode.parse('2526410039006')!;
    expect(roll.product, '2526410');
    expect(roll.grams, isNull);
  });

  test('leaves every other barcode alone', () {
    for (final (barcode, why) in [
      (null, 'nothing scanned'),
      ('', 'nothing scanned'),
      ('5449000000996', 'an ordinary product'),
      ('2889366007208', 'misread: the check digit is wrong'),
      ('28893660', 'too short'),
      ('2691060000000', 'no weight'),
      ('2821019990001', '99 kg'),
      ('2000009681253', "a shop's own number"),
    ]) {
      expect(WeighedBarcode.parse(barcode), isNull, reason: why);
    }
    FoodCountry.apply(selected: 'GB', onlyLocal: false);
    expect(WeighedBarcode.parse(_salmon720), isNull, reason: 'a price there');
  });

  test('a package that is not on the list is found by another one', () async {
    final found = await scan().searchProductByBarcode(_salmon500);
    expect(found.name, 'Lazacfilé bőrrel', reason: 'the most scanned');
    final exact = await scan().searchProductByBarcode(_salmon720);
    expect(exact.name, 'Lazacfilé', reason: 'the very package wins');
  });

  test('a food saved with one package is found by the next', () async {
    final saved = MealDBO.fromMealEntity(
      ProductCatalog.decode(
        catalogBytes([product('2811371014354', 'A pultos sajtom')]),
      ).byBarcode('2811371014354')!,
    );
    final found = await scan(
      saved: [saved],
    ).searchProductByBarcode('2811371005000');
    expect(found.name, 'A pultos sajtom');
  });

  testWidgets('the weight goes along to the page of the product', (
    tester,
  ) async {
    locator.registerFactory<ScannerBloc>(() => ScannerBloc(scan(), _Config()));
    addTearDown(() => locator.unregister<ScannerBloc>());
    MealDetailScreenArguments? opened;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateInitialRoutes: (_) => [
          MaterialPageRoute<void>(
            settings: RouteSettings(
              arguments: ScannerScreenArguments(
                DateTime(2026, 12, 30),
                IntakeTypeEntity.dinner,
                initialBarcode: _salmon500,
              ),
            ),
            builder: (_) => const ScannerScreen(),
          ),
        ],
        onGenerateRoute: (settings) {
          if (settings.name == NavigationOptions.mealDetailRoute) {
            opened = settings.arguments as MealDetailScreenArguments;
          }
          return MaterialPageRoute<void>(builder: (_) => const SizedBox());
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(opened?.mealEntity.name, 'Lazacfilé bőrrel');
    expect(opened?.packageGrams, 500);
  });
}
