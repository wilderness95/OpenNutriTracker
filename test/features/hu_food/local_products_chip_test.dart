import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/hu_food/data/food_country_store.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:opennutritracker/features/hu_food/presentation/food_country_tile.dart';
import 'package:opennutritracker/features/hu_food/presentation/local_products_chip.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../helpers/memory_hive_db_provider.dart';

void main() {
  setUp(() {
    FoodCountry.deviceLocale = () => 'hu_HU';
    locator.registerSingleton(FoodCountryStore(MemoryHiveDBProvider()));
  });
  tearDown(() async {
    FoodCountry.reset();
    await locator.reset();
    await Hive.close();
  });

  Future<void> pump(WidgetTester tester, Widget child, {String app = 'hu'}) =>
      tester.pumpWidget(
        MaterialApp(
          locale: Locale(app),
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          home: Scaffold(body: child),
        ),
      );

  testWidgets('switches the restriction before searching again', (
    tester,
  ) async {
    final filterAtSearch = <String?>[];
    await pump(
      tester,
      LocalProductsChip(
        onChanged: () => filterAtSearch.add(FoodCountry.searchFilterTag),
      ),
    );

    await tester.tap(find.text('Csak magyar termékek'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).selected, isTrue);
    await tester.tap(find.byType(FilterChip));
    await tester.pumpAndSettle();

    expect(filterAtSearch, ['en:hungary', null]);
  });

  testWidgets('names the country in other languages and for other countries', (
    tester,
  ) async {
    await pump(tester, LocalProductsChip(onChanged: () {}), app: 'en');
    expect(find.text('Only Hungarian products'), findsOneWidget);

    FoodCountry.apply(selected: 'SK', onlyLocal: false);
    await pump(tester, LocalProductsChip(key: UniqueKey(), onChanged: () {}));
    expect(find.text('Csak: Szlovákia'), findsOneWidget);
  });

  testWidgets('is absent when the country is unknown', (tester) async {
    FoodCountry.deviceLocale = () => 'C';
    await pump(tester, LocalProductsChip(onChanged: () {}), app: 'en');
    expect(find.byType(FilterChip), findsNothing);
  });

  testWidgets('the country is picked in settings, and can be automatic again', (
    tester,
  ) async {
    await pump(tester, const FoodCountryTile());
    expect(find.text('Automatikus (Magyarország)'), findsOneWidget);

    await tester.tap(find.byType(FoodCountryTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ausztria'));
    await tester.pumpAndSettle();
    expect(FoodCountry.offTag, 'en:austria');
    expect(find.text('Ausztria'), findsOneWidget);

    await tester.tap(find.byType(FoodCountryTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatikus (Magyarország)'));
    await tester.pumpAndSettle();
    expect(FoodCountry.selected, isNull);
    expect(FoodCountry.offTag, 'en:hungary');
  });
}
