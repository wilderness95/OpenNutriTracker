import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/off_data_source.dart';
import 'package:opennutritracker/features/hu_food/data/disabled_sp_food_data_source.dart';
import 'package:opennutritracker/features/hu_food/data/hu_products_repository.dart';
import 'package:opennutritracker/features/hu_food/data/product_catalog_store.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'catalog_fixture.dart';

class _Bundle extends CachingAssetBundle {
  final List<int>? bytes;

  _Bundle(this.bytes);

  @override
  Future<ByteData> load(String key) async => bytes == null
      ? throw StateError('no asset')
      : ByteData.sublistView(Uint8List.fromList(bytes!));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PackageInfo.setMockInitialValues(
    appName: 'test',
    packageName: 'test',
    version: '1',
    buildNumber: '1',
    buildSignature: '',
  );

  final old = catalogBytes([product('5990000000001', 'Tejföl')]);
  final fresh = catalogBytes([
    product('5990000000001', 'Tejföl'),
    product('5990000000002', 'Túró Rudi'),
  ], date: '2027-02-02');

  late Directory directory;
  late DateTime now;
  late int requests;
  late Future<http.Response> Function() answer;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('catalog');
    now = DateTime(2027, 2, 5);
    requests = 0;
    answer = () async => http.Response.bytes(fresh, 200);
  });

  tearDown(() {
    FoodCountry.reset();
    directory.deleteSync(recursive: true);
  });

  ProductCatalogStore store({List<int>? bundled}) => ProductCatalogStore(
    client: () => MockClient((request) {
      expect(request.url, ProductCatalogStore.downloadUrl);
      requests++;
      return answer();
    }),
    bundle: () => _Bundle(bundled ?? old),
    directory: () async => directory,
    now: () => now,
  );

  test('a newer download replaces the bundled list, now and later', () async {
    final first = store();
    expect((await first.load()).length, 1);
    await first.updateIfDue();
    expect((await first.load()).length, 2);
    expect((await store().load()).length, 2);
    // An app update that brings a newer list wins again.
    final newer = catalogBytes([], date: '2027-03-02');
    expect((await store(bundled: newer).load()).length, 0);
  });

  test('looks only when the list is old, and then once a week', () async {
    now = DateTime(2027, 1, 20);
    await store().updateIfDue();
    expect(requests, 0);

    now = DateTime(2027, 2, 5);
    answer = () async => http.Response('', 404);
    await store().updateIfDue();
    await store().updateIfDue();
    expect(requests, 1);

    now = DateTime(2027, 2, 13);
    await store().updateIfDue();
    expect(requests, 2);
  });

  test('offline does not cost a week', () async {
    answer = () => throw http.ClientException('offline');
    await store().updateIfDue();
    answer = () async => http.Response.bytes(fresh, 200);
    final next = store();
    await next.updateIfDue();
    expect((await next.load()).length, 2);
  });

  test('a damaged or older download changes nothing', () async {
    final catalogs = store();
    answer = () async => http.Response('<html>', 200);
    await expectLater(catalogs.update(), throwsException);
    answer = () async => http.Response.bytes(old, 200);
    expect(await catalogs.update(), isFalse);
    expect((await catalogs.load()).length, 1);
    File('${directory.path}/hu_products.gz').writeAsStringSync('broken');
    expect((await store().load()).length, 1);
  });

  group('the repository', () {
    late Future<http.Response> Function() off;
    late int asked;

    HuProductsRepository repository() => HuProductsRepository(
      OFFDataSource(
        clientFactory: () => MockClient((_) {
          asked++;
          return off();
        }),
      ),
      DisabledSpFoodDataSource(),
      store(),
    );

    http.Response page(String hits) => http.Response(
      '{"hits": [$hits], "count": 1, "page": 1, "page_size": 100}',
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    String hit(String code, String name) =>
        '{"code": "$code", "product_name": "$name", "nutriments": '
        '{"energy-kcal_100g": 206, "fat_100g": 20, "carbohydrates_100g": 3.5, '
        '"proteins_100g": 2.8}}';

    setUp(() {
      now = DateTime(2027, 1, 1);
      asked = 0;
      FoodCountry.apply(selected: 'HU', onlyLocal: false);
      off = () async => page(
        '${hit('5990000000001', 'Tejfol')}, ${hit('4000000000001', 'Tejföl X')}',
      );
    });

    Future<List<String?>> names(String query) async => [
      for (final meal in await repository().getOFFProductsByString(query))
        meal.name,
    ];

    test('lists local products first and each barcode once', () async {
      expect(await names('tejfol'), ['Tejföl', 'Tejföl X']);
    });

    test('gets by on them without a network', () async {
      off = () => throw const SocketException('offline');
      expect(await names('tejfol'), ['Tejföl']);
      await expectLater(names('banán'), throwsException);
    });

    test('scans from the phone, for shoppers in Hungary only', () async {
      final products = repository();
      expect((await products.getLocalProduct('5990000000001'))?.name, 'Tejföl');
      expect(await products.getLocalProduct('4000000000001'), isNull);
      expect(asked, 0);

      FoodCountry.apply(selected: 'DE', onlyLocal: false);
      expect(await products.getLocalProduct('5990000000001'), isNull);
      expect(await names('tejfol'), ['Tejfol', 'Tejföl X']);
    });
  });
}
