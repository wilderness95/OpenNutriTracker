import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/products_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/search_debounce.dart';

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);
}

MealEntity _meal(String name) => MealEntity(
  code: name,
  name: name,
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: MealSourceEntity.off,
);

SearchProductsResult _result(List<String> names) => SearchProductsResult(
  meals: [for (final name in names) _meal(name)],
  remoteSourceEmpty: false,
);

/// The phone knows [phone]; the network answers when told to.
class _Search extends Fake implements SearchProductsUseCase {
  final phone = ['tejföl', 'tej', 'tejszín'];
  final online = <String, Completer<SearchProductsResult>>{};

  @override
  Future<SearchProductsResult?> searchProductsOnPhone(String query) async =>
      _result([
        for (final name in phone)
          if (name.contains(query)) name,
      ]);

  @override
  Future<SearchProductsResult> searchOFFProductsByString(
    String query, {
    bool skipRemote = false,
  }) => (online[query] = Completer()).future;
}

void main() {
  late _Search search;
  late ProductsBloc bloc;

  setUp(() {
    search = _Search();
    bloc = ProductsBloc(
      search,
      _Config(),
      searchOnPhone: search.searchProductsOnPhone,
    );
  });
  tearDown(() => bloc.close());

  Future<void> moment() =>
      Future<void>.delayed(const Duration(milliseconds: 20));
  Future<void> typingPause() =>
      Future<void>.delayed(searchDebounceDuration + _slack);

  void type(String text) =>
      bloc.add(SearchInputChangedEvent(searchString: text));

  String shown() => switch (bloc.state) {
    ProductsLoadedState(:final products, :final searchingOnline) =>
      '${products.map((p) => p.name).join(' ')}${searchingOnline ? ' …' : ''}',
    ProductsLoadingState() => 'spinner',
    ProductsInitial() => '-',
    _ => 'failed',
  };

  test('every keystroke is answered at once, the network asked once', () async {
    type('te');
    await moment();
    expect(shown(), 'tejföl tej tejszín …');
    type('tejf');
    await moment();
    expect(shown(), 'tejföl …');
    expect(search.online, isEmpty);

    await typingPause();
    expect(search.online.keys, ['tejf']);
    expect(shown(), 'tejföl …', reason: 'no spinner over what is there');
    search.online['tejf']!.complete(_result(['tejföl', 'tejfölös chips']));
    await moment();
    expect(shown(), 'tejföl tejfölös chips');
  });

  test('back to a finished query within the pause searches again', () async {
    type('tejf');
    await typingPause();
    search.online['tejf']!.complete(_result(['tejföl', 'tejfölös chips']));
    await moment();

    type('tejs');
    await moment();
    expect(shown(), 'tejszín …');
    type('tejf');
    await moment();
    expect(shown(), 'tejföl …');
    await typingPause();
    search.online['tejf']!.complete(_result(['tejföl', 'tejfölös chips']));
    await moment();
    expect(shown(), 'tejföl tejfölös chips', reason: 'not stuck half done');
  });

  test('nothing on the phone shows the spinner, then the network', () async {
    type('tejf');
    await moment();
    type('quinoa');
    await moment();
    expect(shown(), 'spinner');
    await typingPause();
    search.online['quinoa']!.complete(_result(['quinoa']));
    await moment();
    expect(shown(), 'quinoa');
  });

  test(
    'too short a text clears at once and drops what is on its way',
    () async {
      type('tejf');
      await typingPause();
      type('t');
      await moment();
      expect(shown(), '-');
      search.online['tejf']!.complete(_result(['tejföl']));
      await moment();
      expect(shown(), '-');
    },
  );

  test('a submit does not wait, and keeps finished results in place', () async {
    bloc.add(const LoadProductsEvent(searchString: 'tejf'));
    await moment();
    expect(shown(), 'tejföl …');
    search.online['tejf']!.complete(_result(['tejföl', 'tejfölös chips']));
    await moment();

    bloc.add(const LoadProductsEvent(searchString: 'tejf'));
    await moment();
    expect(shown(), 'tejföl tejfölös chips');
    search.online['tejf']!.complete(_result(['tejföl', 'tejfölös']));
    await moment();
    expect(shown(), 'tejföl tejfölös');
  });
}

const _slack = Duration(milliseconds: 60);
