import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/off_data_source.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/hu_food/data/basic_foods_data_source.dart';
import 'package:opennutritracker/features/hu_food/data/hu_products_repository.dart';
import 'package:opennutritracker/features/hu_food/data/product_catalog_store.dart';
import 'package:opennutritracker/features/hu_food/domain/basic_foods.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';

import 'basic_foods_fixture.dart';

final _bytes = basicFoodsBytes([
  basicFood(
    1,
    'Burgonya, főtt',
    aliases: 'krumpli, pityóka',
    portions: '1 közepes=120;1 kicsi=70.5',
  ),
  basicFood(2, 'Burgonya, nyers', aliases: 'krumpli'),
  basicFood(3, 'Csirkemell, nyers'),
  basicFood(4, 'Mellfilé, pulyka'),
  basicFood(5, 'Almalé', unit: 'ml', portions: '1 pohár=200'),
  basicFood(6, 'Gulyásleves', aliases: 'gulyás', source: 'hu_dish'),
]);

class _Bundle extends Fake implements AssetBundle {
  final List<int>? bytes;
  int loads = 0;

  _Bundle(this.bytes);

  @override
  Future<ByteData> load(String key) async {
    loads++;
    expect(key, BasicFoodsDataSource.asset);
    return ByteData.sublistView(Uint8List.fromList(bytes!));
  }
}

class _NoCatalogs extends Fake implements ProductCatalogStore {}

void main() {
  final foods = BasicFoods.decode(_bytes);
  List<String?> names(String query) => [
    for (final food in foods.search(query)) food.name,
  ];

  group('BasicFoods', () {
    test('finds foods without accents and in the order of the file', () {
      expect(names('burgonya'), ['Burgonya, főtt', 'Burgonya, nyers']);
      expect(names('fott burg'), ['Burgonya, főtt']);
      expect(names('szalonna'), isEmpty);
      expect(names(' '), isEmpty);
    });

    test('shows the other name a food was found by', () {
      expect(names('krump'), [
        'Krumpli (burgonya), főtt',
        'Krumpli (burgonya), nyers',
      ]);
      expect(names('főtt krumpli'), ['Krumpli (burgonya), főtt']);
      // Though "gulyás" is in the name too.
      expect(names('gulyás'), ['Gulyás (gulyásleves)']);
      expect(names('gulyá'), ['Gulyásleves']);
    });

    test('knows a compound by its end, a fragment only for want of better', () {
      expect(names('leves'), ['Gulyásleves']);
      expect(names('mell'), ['Csirkemell, nyers', 'Mellfilé, pulyka']);
      expect(names('kemell'), ['Csirkemell, nyers']);
      expect(names('kemel'), ['Csirkemell, nyers']);
      expect(names('mel'), ['Mellfilé, pulyka']);
    });

    test('refuses a file of another format or with missing rows', () {
      for (final bytes in [
        basicFoodsBytes(['1\tcsonka sor']),
        gzip.encode(
          utf8.encode(
            utf8.decode(gzip.decode(_bytes)).replaceFirst('\t6\n', '\t7\n'),
          ),
        ),
        gzip.encode(utf8.encode('#kalorianaplo-alapetelek\t2\t0\n')),
      ]) {
        expect(() => BasicFoods.decode(bytes), throwsFormatException);
      }
    });
  });

  group('the search of the repository', () {
    HuProductsRepository repository(_Bundle bundle) => HuProductsRepository(
      OFFDataSource(),
      BasicFoodsDataSource(bundle: () => bundle),
      _NoCatalogs(),
    );
    setUp(() => FoodCountry.apply(selected: 'HU', onlyLocal: false));
    tearDown(FoodCountry.reset);

    test('gives foods with their values, unit and portions', () async {
      final bundle = _Bundle(_bytes);
      final products = repository(bundle);
      expect(products.foodsOnPhone, isTrue);

      final potato = (await products.getSupabaseFoodsByString('krumpli')).first;
      expect(potato.source, MealSourceEntity.fdc);
      expect(potato.code, '1');
      expect(potato.nutriments.energyKcal100, 76);
      expect(potato.nutriments.vitaminC100, 17);
      expect(potato.mealUnit, 'g');
      expect(potato.servingSize, '1 közepes (120 g)');
      expect(potato.scalableServingQuantity, 120);
      expect(
        [for (final p in potato.portions) (p.label, p.gramWeight, p.localized)],
        [('1 közepes', 120, true), ('1 kicsi', 70.5, true)],
      );

      final juice = (await products.getSupabaseFoodsByString('almale')).single;
      expect(juice.mealUnit, 'ml');
      expect(juice.servingSize, '1 pohár (200 ml)');

      final soup = (await products.getSupabaseFoodsByString('gulyas')).single;
      expect(soup.portions, isEmpty);
      expect(bundle.loads, 1);
    });

    test('finds nothing outside Hungary', () async {
      FoodCountry.apply(selected: 'DE', onlyLocal: false);
      final bundle = _Bundle(_bytes);
      expect(
        await repository(bundle).getSupabaseFoodsByString('burgonya'),
        isEmpty,
      );
      expect(bundle.loads, 0);
    });

    test('goes on without a list it cannot read', () async {
      expect(
        await repository(_Bundle([1, 2])).getSupabaseFoodsByString('burgonya'),
        isEmpty,
      );
    });
  });
}
