import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_cubit.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_entry_screen.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_screen.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_trend_card.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../hu_steps/fake_steps.dart';

Finder _id(String identifier) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.identifier == identifier,
);

void main() {
  final today = DateUtils.dateOnly(DateTime.now());
  final before = today.subtract(const Duration(days: 28));
  late BodyCubit cubit;

  setUp(() async {
    Hive.init('.');
    final provider = StepsHiveProvider();
    cubit = BodyCubit(BodyStore(provider), provider);
    await cubit.load();
    locator.registerSingleton<BodyCubit>(cubit);
  });

  tearDown(() async {
    await cubit.close();
    await locator.reset();
    await Hive.close();
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('hu'),
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        routes: {NavigationOptions.bodyRoute: (_) => const BodyScreen()},
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(BodyPart part) => find.descendant(
    of: _id('body-field-${part.name}'),
    matching: find.byType(TextField),
  );

  testWidgets('from no measurement to the first one, with a comma', (
    tester,
  ) async {
    await pump(tester, const BodyScreen());
    expect(find.text('Még nincs mérés'), findsOneWidget);

    await tester.tap(_id('body-add'));
    await tester.pumpAndSettle();
    await tester.enterText(field(BodyPart.waist), '92,5');
    await tester.enterText(field(BodyPart.hips), '104');
    await tester.tap(_id('body-entry-save'));
    await tester.pumpAndSettle();

    expect(find.text('Mérés elmentve'), findsOneWidget);
    expect(find.text('92,5 cm'), findsOneWidget);
    expect(find.text('104 cm'), findsOneWidget);
    expect(cubit.state.on(BodyPart.waist, today), 92.5);
  });

  testWidgets('a value no body has is refused, and nothing is stored', (
    tester,
  ) async {
    await pump(tester, const BodyEntryScreen());
    await tester.enterText(field(BodyPart.waist), '9');
    await tester.enterText(field(BodyPart.belly), '95');
    await tester.tap(_id('body-entry-save'));
    await tester.pumpAndSettle();

    expect(find.text('10 és 300 cm között'), findsOneWidget);
    expect(cubit.state.readings, isEmpty);
  });

  testWidgets('saving nothing says so', (tester) async {
    await pump(tester, const BodyEntryScreen());
    await tester.tap(_id('body-entry-save'));
    await tester.pump();
    expect(find.text('Legalább egy méretet töltsön ki'), findsOneWidget);
  });

  testWidgets('the change since the first, on Trends and in the list', (
    tester,
  ) async {
    await cubit.save(before, {BodyPart.waist: 92.5, BodyPart.hips: 104});
    await cubit.save(today, {BodyPart.waist: 88, BodyPart.hips: 104.5});
    await pump(tester, const Scaffold(body: BodyTrendCard()));
    expect(find.text('−4,5 cm'), findsOneWidget);
    expect(find.text('+0,5 cm'), findsOneWidget);

    await tester.tap(_id('trends-body-card'));
    await tester.pumpAndSettle();
    expect(find.text('Összesen az első mérés óta'), findsOneWidget);
    expect(find.text('−4 cm'), findsOneWidget);
    expect(find.text('88 cm'), findsOneWidget);
  });

  testWidgets('one part: goal, correcting a day, deleting with undo', (
    tester,
  ) async {
    await cubit.save(before, {BodyPart.waist: 92.5});
    await cubit.save(today, {BodyPart.waist: 88});
    await pump(tester, const BodyScreen());
    await tester.tap(_id('body-part-waist'));
    await tester.pumpAndSettle();

    await tester.tap(_id('body-part-goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '80');
    await tester.tap(find.text('Mentés'));
    await tester.pumpAndSettle();
    expect(cubit.state.goals, {BodyPart.waist: 80});
    expect(find.text('80 cm'), findsOneWidget);

    // The older day, to correct it.
    await tester.tap(find.byKey(ValueKey(before)));
    await tester.pumpAndSettle();
    expect(find.text('92,5'), findsOneWidget);
    await tester.enterText(field(BodyPart.waist), '93');
    await tester.tap(_id('body-entry-save'));
    await tester.pumpAndSettle();
    expect(cubit.state.on(BodyPart.waist, before), 93);

    await tester.drag(find.byKey(ValueKey(today)), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(cubit.state.on(BodyPart.waist, today), isNull);
    await tester.tap(find.text('Visszavonás'));
    await tester.pumpAndSettle();
    expect(cubit.state.on(BodyPart.waist, today), 88);
  });

  testWidgets('clearing a field removes that day\'s value', (tester) async {
    await cubit.save(today, {BodyPart.waist: 88, BodyPart.hips: 104});
    await pump(tester, const BodyEntryScreen());
    await tester.enterText(field(BodyPart.waist), '');
    await tester.tap(_id('body-entry-save'));
    await tester.pumpAndSettle();
    expect(cubit.state.readings, {
      BodyPart.hips: [(day: today, cm: 104.0)],
    });
  });
}
