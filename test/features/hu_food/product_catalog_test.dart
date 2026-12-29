import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/hu_food/domain/fold_accents.dart';
import 'package:opennutritracker/features/hu_food/domain/product_catalog.dart';

import 'catalog_fixture.dart';

void main() {
  final catalog = ProductCatalog.decode(
    catalogBytes([
      product('00000017', 'Kenyér', brand: 'Lidl'),
      product('20000001', 'Tejfölös-hagymás burgonyachips', brand: 'Chio'),
      product('5990000000001', 'Tejföl 20%', brand: 'Mizo', scans: 9),
      product('5990000000002', 'Tejföl 12%', brand: 'Riska', scans: 2),
      product('5990000000003', 'Frissföl', brand: 'Tejföl Kft.'),
      product('5990000000004', 'Pulykamellfilé', brand: 'Gallicoop'),
    ]),
  );
  List<String?> names(String query) => [
    for (final meal in catalog.search(query)) meal.name,
  ];

  test('finds words without accents, the most scanned first', () {
    expect(names('tejfol'), [
      'Tejföl 20%',
      'Tejföl 12%',
      'Tejfölös-hagymás burgonyachips',
      'Frissföl',
    ]);
    expect(names('TEJFÖL mizo'), ['Tejföl 20%']);
  });

  test('finds beginnings and fragments, but not from two letters', () {
    expect(names('tejf'), hasLength(4));
    expect(names('mellfil'), ['Pulykamellfilé']);
    expect(names('ly'), isEmpty);
    expect(names('ke'), ['Kenyér']);
    expect(names('%'), isEmpty);
    expect(names('tejföl nincsilyen'), isEmpty);
  });

  test('finds barcodes whatever their leading zeros', () {
    expect(catalog.byBarcode('5990000000001')?.name, 'Tejföl 20%');
    expect(catalog.byBarcode('0000020000001')?.brands, 'Chio');
    expect(catalog.byBarcode('17')?.name, 'Kenyér');
    expect(catalog.byBarcode('5990000000009'), isNull);
    expect(catalog.byBarcode('599'), isNull);
    expect(catalog.byBarcode(''), isNull);
  });

  test('a product becomes an Open Food Facts meal in the app\'s units', () {
    final meal = catalog.byBarcode('20000001')!;
    expect(meal.source, MealSourceEntity.off);
    expect(meal.detailed, isFalse);
    expect((meal.mealQuantity, meal.mealUnit), ('330', 'g'));
    expect((meal.servingQuantity, meal.servingSize), (30, '30 g'));
    expect(meal.nutriments.energyKcal100, 206);
    expect(meal.nutriments.saturatedFat100, isNull);
    expect(meal.nutriments.sodium100, 40);
    expect(
      meal.mainImageUrl,
      'https://images.openfoodfacts.org/images/products/'
      '000/002/000/0001/front_hu.12.400.jpg',
    );
  });

  test('refuses files it does not understand', () {
    final good = utf8.decode(gzip.decode(catalogBytes([product('1', 'A')])));
    for (final bad in [
      '',
      'not found',
      good.replaceFirst('\t1\t', '\t2\t'),
      good.replaceFirst('kcal', 'kj'),
      good.substring(0, good.length - 20).split('\n').take(2).join('\n'),
    ]) {
      expect(
        () => ProductCatalog.decode(gzip.encode(utf8.encode(bad))),
        throwsFormatException,
        reason: bad,
      );
    }
    expect(() => ProductCatalog.decode([1, 2, 3]), throwsException);
  });

  test('accents of the neighbours fold too', () {
    expect(foldAccents('ÁRVÍZTŰRŐ Müßli Čaj'), 'arvizturo mussli caj');
  });

  test('the list the app ships is readable and finds the everyday', () {
    final shipped = ProductCatalog.decode(
      File('assets/hu_food/products.tsv.gz').readAsBytesSync(),
    );
    expect(shipped.length, greaterThan(10000));
    for (final query in ['tejfol', 'turo rudi', 'kenyer', 'csirkemell']) {
      expect(shipped.search(query), isNotEmpty, reason: query);
    }
  });
}
