import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/sp_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_const.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/util/meal_relevance_ranker.dart';
import 'package:opennutritracker/features/hu_food/data/basic_foods_data_source.dart';
import 'package:opennutritracker/features/hu_food/domain/basic_foods.dart';
import 'package:opennutritracker/features/hu_food/domain/hungarian_food_emoji.dart';
import 'package:opennutritracker/features/hu_food/domain/product_catalog.dart';
import 'package:opennutritracker/features/hu_food/presentation/basic_foods_tile.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The lists as they are in the app.
final foods = BasicFoods.decode(
  File(BasicFoodsDataSource.asset).readAsBytesSync(),
);
final products = ProductCatalog.decode(
  File('assets/hu_food/products.tsv.gz').readAsBytesSync(),
);

class _Loaded extends BasicFoodsDataSource {
  @override
  Future<BasicFoods> load() async => foods;
}

void main() {
  final meals = foods.all.map(MealEntity.fromSpFood).toList();

  test('every food has a number, a name, sound values and a portion', () {
    expect(meals.length, greaterThan(900));
    expect({for (final meal in meals) meal.code}, hasLength(meals.length));
    expect({for (final meal in meals) meal.name}, hasLength(meals.length));
    for (final (i, food) in foods.all.indexed) {
      final values = meals[i].nutriments;
      final name = meals[i].name;
      expect(validateNutriments(values).isConsistent, isTrue, reason: name);
      expect(values.energyKcal100, inInclusiveRange(0, 900), reason: name);
      expect(values.fat100, isNotNull, reason: name);
      expect(values.carbohydrates100, isNotNull, reason: name);
      expect(values.proteins100, isNotNull, reason: name);
      expect(SPConst.foodSourceDisplayNames, contains(food.source));
      expect(foods.portionsOf([food.foodId!]), isNotEmpty, reason: name);
      expect(meals[i].mealUnit, anyOf('g', 'ml'), reason: name);
    }
  });

  test('nearly every food has a picture', () {
    final without = [
      for (final meal in meals)
        if (hungarianFoodEmoji(meal.name!) == null) meal.name,
    ];
    expect(without.length, lessThan(meals.length * 0.05), reason: '$without');
  });

  test('a glance at the values', () {
    MealNutrimentsEntity values(String name) =>
        meals.singleWhere((meal) => meal.name == name).nutriments;
    expect(values('Alma').energyKcal100, closeTo(55, 6));
    expect(values('Tojás, nyers').proteins100, closeTo(12, 1.5));
    expect(values('Rizs, főtt').energyKcal100, closeTo(120, 15));
    expect(values('Só').sodium100, closeTo(39000, 1500));
    // µg in the table, mg in the app.
    expect(values('Banán').vitaminB6100, closeTo(0.36, 0.2));
    expect(values('Sör, világos').energyKcal100, closeTo(40, 5));
    expect(values('Gulyásleves').energyKcal100, closeTo(80, 25));
    expect(values('Gulyásleves').vitaminC100, isNull);
  });

  test('what people type finds what they mean, ahead of the products', () {
    const expected = {
      'tej': 'Tej, 2,8%-os',
      'tejfol 20': 'Tejföl, 20%-os',
      'krumpli': 'Krumpli (burgonya), főtt',
      'főtt rizs': 'Rizs, főtt',
      'főtt tojás': 'Tojás, főtt',
      'csirkemell': 'Csirkemell, nyers',
      'csirkemell filé': 'Csirkemell filé (csirkemell), nyers',
      'rántott hús': 'Rántott hús (rántott csirkemell)',
      'pörkölt': 'Marhapörkölt',
      'csirke pörkölt': 'Csirkepörkölt',
      'lencse főzelék': 'Lencsefőzelék',
      'gulyás': 'Gulyás (gulyásleves)',
      'lángos': 'Lángos, natúr',
      'kenyér': 'Kenyér, fehér',
      'kávé': 'Kávé, fekete',
      'sör': 'Sör, világos',
      'alma': 'Alma',
      'só': 'Só',
    };
    for (final MapEntry(key: query, value: name) in expected.entries) {
      final all = mergeAndRankMeals(
        foods.search(query).map(MealEntity.fromSpFood).toList(),
        products.search(query),
        query,
      );
      expect(all.first.name, name, reason: query);
    }
  });

  testWidgets('the settings count the foods and credit the table', (
    tester,
  ) async {
    locator.registerSingleton<SpFoodDataSource>(_Loaded());
    addTearDown(() => locator.unregister<SpFoodDataSource>());
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('hu'),
        localizationsDelegates: [
          S.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: [Locale('en'), Locale('hu')],
        home: Material(child: BasicFoodsTile()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('${foods.length} étel'), findsOneWidget);
    expect(find.textContaining('Max Rubner-Institut'), findsOneWidget);
    expect(find.textContaining('CC BY 4.0'), findsOneWidget);
  });
}
