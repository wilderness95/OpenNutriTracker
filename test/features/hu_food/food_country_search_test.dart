import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/core/utils/off_country.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/off_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/sp_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_product_dto.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/hu_food/data/food_country_store.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country_names.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../helpers/memory_hive_db_provider.dart';

/// A hit as search.openfoodfacts.org returned it on 2026-12-29: no
/// `countries_tags`, and the brand behind a language prefix.
Map<String, dynamic> _hit(
  String code,
  String name, {
  String country = 'en:hungary',
}) => {
  'code': code,
  'brands': ['xx:Nádudvari'],
  'countries': [country],
  'nutriments': {'energy-kcal_100g': 206.0},
  'product_name': name,
  '_score': 20.7,
};

String _page(List<Map<String, dynamic>> hits) => jsonEncode({
  'hits': hits,
  'page': 1,
  'page_size': 100,
  'page_count': 1,
  'count': hits.length,
});

class _NoIntakes extends Fake implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => const [];
}

class _NoCustomMeals extends Fake implements CustomMealDataSource {
  @override
  List<MealDBO> getAllCustomMeals() => const [];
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

class _Cache extends Fake implements RemoteSearchCacheDataSource {
  final List<MealDBO> meals;

  _Cache(this.meals);

  @override
  Future<void> cacheFromSearch(Iterable<MealDBO> meals) async {}

  @override
  List<MealDBO> getAllByMostRecentlyTouched() => meals;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    PackageInfo.setMockInitialValues(
      appName: 'test',
      packageName: 'test',
      version: '0.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  setUp(() => FoodCountry.deviceLocale = () => 'hu_HU');
  tearDown(() {
    FoodCountry.reset();
    AppLocale.reset();
  });

  group('ranking', () {
    test('Hungarian products come before equally good foreign ones', () async {
      final repository = ProductsRepository(
        OFFDataSource(
          clientFactory: () => MockClient(
            (_) async => http.Response.bytes(
              utf8.encode(
                _page([
                  _hit('de', 'Tejföl', country: 'en:germany'),
                  _hit('hu', 'Tejföl'),
                ]),
              ),
              200,
            ),
          ),
        ),
        SpFoodDataSource(),
      );
      final found = await repository.getOFFProductsByString('tejföl');
      expect(found.map((meal) => meal.code), ['hu', 'de']);
    });
  });

  group('FoodCountry', () {
    void setUpPhone({required String device, required String app}) {
      FoodCountry.deviceLocale = () => device;
      AppLocale.select(app);
    }

    test('follows the device by default', () {
      setUpPhone(device: 'de_AT', app: 'de');
      expect(FoodCountry.code, 'AT');
      setUpPhone(device: 'hu_HU', app: 'hu');
      expect(FoodCountry.offTag, 'en:hungary');
      setUpPhone(device: 'hu_RO', app: 'hu');
      expect(FoodCountry.offTag, 'en:romania');
    });

    test('is Hungary in a Hungarian app on a phone in another language', () {
      setUpPhone(device: 'en_US', app: 'hu');
      expect(FoodCountry.code, 'HU');
    });

    test('is unknown on a device whose country has no tag', () {
      setUpPhone(device: 'en_ZZ', app: 'en');
      expect(FoodCountry.code, isNull);
      expect(FoodCountry.offTag, isNull);
    });

    test('a picked country outranks the device', () {
      FoodCountry.apply(selected: 'SK', onlyLocal: false);
      expect(FoodCountry.offTag, 'en:slovakia');
    });

    test('nothing is sent unless the search is restricted', () {
      expect(FoodCountry.searchFilterTag, isNull);
      FoodCountry.apply(selected: null, onlyLocal: true);
      expect(FoodCountry.searchFilterTag, 'en:hungary');
    });

    test('every searchable country has a name', () {
      for (final code in OffCountry.countryCodes) {
        expect(foodCountryName(code, hungarian: true), isNot(code));
        expect(foodCountryName(code, hungarian: false), isNot(code));
      }
    });
  });

  test('both settings survive a restart', () async {
    Hive.init('.');
    addTearDown(() async {
      await Hive.close();
      await Hive.deleteFromDisk();
    });
    final store = FoodCountryStore(MemoryHiveDBProvider());
    await store.setCountry('AT');
    await store.setOnlyLocal(true);

    FoodCountry.apply(selected: null, onlyLocal: false);
    await store.load();
    expect(FoodCountry.selected, 'AT');
    expect(FoodCountry.onlyLocal, isTrue);

    await store.setCountry(null);
    FoodCountry.apply(selected: 'SK', onlyLocal: true);
    await store.load();
    expect(FoodCountry.selected, isNull);
  });

  group('the "only Hungarian products" switch', () {
    test(
      'restricts the search, and the legacy fallback the same way',
      () async {
        FoodCountry.apply(selected: 'HU', onlyLocal: true);
        final urls = <Uri>[];
        final source = OFFDataSource(
          clientFactory: () => MockClient((request) async {
            urls.add(request.url);
            return http.Response('down', 502);
          }),
        );
        await expectLater(
          source.fetchSearchWordResults('nádudvari tejföl'),
          throwsA(anything),
        );

        expect(
          urls.first.queryParameters['q'],
          '(nádudvari tejföl) AND countries:"en:hungary"',
        );
        expect(urls.last.path, '/cgi/search.pl');
        expect(urls.last.queryParameters['search_terms'], 'nádudvari tejföl');
        expect(urls.last.queryParameters['tagtype_0'], 'countries');
        expect(urls.last.queryParameters['tag_0'], 'en:hungary');
      },
    );

    group('and the cache of earlier searches', () {
      Future<List<String?>> search({required bool online}) async {
        final useCase = SearchProductsUseCase(
          ProductsRepository(
            OFFDataSource(
              clientFactory: () => MockClient(
                (_) async => online
                    ? http.Response.bytes(
                        utf8.encode(_page([_hit('hu', 'Tejföl')])),
                        200,
                      )
                    : http.Response('down', 502),
              ),
            ),
            SpFoodDataSource(),
          ),
          _NoIntakes(),
          _NoCustomMeals(),
          _Cache([
            MealDBO.fromMealEntity(
              MealEntity.fromOFFProduct(
                OFFProductDTO.fromJson(
                  _hit('de', 'Tejföl', country: 'en:germany'),
                ),
              ),
            ),
          ]),
          _NoRecipes(),
          _Config(),
        );
        final result = await useCase.searchOFFProductsByString('tejföl');
        return [for (final meal in result.meals) meal.code];
      }

      test('it is left out while the switch is on', () async {
        expect(await search(online: true), ['hu', 'de']);
        FoodCountry.apply(selected: 'HU', onlyLocal: true);
        expect(await search(online: true), ['hu']);
      });

      test('it still answers when Open Food Facts cannot', () async {
        FoodCountry.apply(selected: 'HU', onlyLocal: true);
        expect(await search(online: false), ['de']);
      });
    });
  });
}
