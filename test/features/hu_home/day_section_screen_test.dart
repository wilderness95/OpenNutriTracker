import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/physical_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/hu_home/presentation/day_section_screen.dart';

import 'fake_home.dart';

void main() {
  const dinner = MealOfDayScreen(type: IntakeTypeEntity.dinner);
  late HomeFakes fakes;

  setUp(() => fakes = HomeFakes()..register());
  tearDown(locator.reset);

  testWidgets('a swiped entry is gone before the store has finished', (
    tester,
  ) async {
    fakes.home.state = loadedHome(supplied: 200, dinner: ['Leves', 'Kenyér']);
    await pumpHome(tester, dinner);

    fakes.home.deletion = Completer();
    await tester.fling(find.text('Leves'), const Offset(-500, 0), 2000);
    await tester.pumpAndSettle();
    expect(fakes.home.deleted, isEmpty);
    expect(find.text('Leves'), findsNothing);
    expect(find.textContaining('100 / 400'), findsOneWidget);

    // Something else reloads the page meanwhile: it must not come back.
    fakes.home.show(HomeLoadingState());
    fakes.home.show(loadedHome(supplied: 201, dinner: ['Leves', 'Kenyér']));
    await tester.pump();
    expect(find.text('Leves'), findsNothing);

    fakes.home.deletion!.complete();
    await tester.pump();
    expect(fakes.home.deleted, ['Leves']);
    fakes.home.show(loadedHome(supplied: 100, dinner: ['Kenyér']));
    await tester.pump();

    // An undo stores it again.
    fakes.home.show(loadedHome(supplied: 200, dinner: ['Leves', 'Kenyér']));
    await tester.pump();
    expect(find.text('Leves'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('an entry whose deletion failed comes back', (tester) async {
    fakes.home.state = loadedHome(supplied: 100, dinner: ['Leves']);
    await pumpHome(tester, dinner);

    fakes.home.deletion = Completer();
    await tester.fling(find.text('Leves'), const Offset(-500, 0), 2000);
    await tester.pumpAndSettle();
    fakes.home.deletion!.completeError(StateError('disk full'));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isStateError);
    expect(find.text('Leves'), findsOneWidget);
  });

  testWidgets('a swipe to the right does nothing', (tester) async {
    fakes.home.state = loadedHome(supplied: 100, dinner: ['Leves']);
    await pumpHome(tester, dinner);
    await tester.fling(find.text('Leves'), const Offset(500, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text('Leves'), findsOneWidget);
  });

  testWidgets('a held food can be moved to another meal', (tester) async {
    fakes.home.state = loadedHome(supplied: 100, dinner: ['Leves']);
    await pumpHome(tester, dinner);
    expect(find.text('Ebéd'), findsNothing);

    final finger = await tester.startGesture(
      tester.getCenter(find.text('Leves')),
    );
    await tester.pump(const Duration(seconds: 1));
    await finger.moveBy(const Offset(0, 20));
    await tester.pumpAndSettle();
    await finger.moveTo(tester.getCenter(find.text('Ebéd')));
    await tester.pump();
    await finger.up();
    await tester.pumpAndSettle();

    expect(fakes.mealDetail.added, [('Leves', IntakeTypeEntity.lunch)]);
    expect(fakes.home.deleted, ['Leves']);
    expect(fakes.home.events, [const LoadItemsEvent()]);
    expect(find.text('Ebéd'), findsNothing);
  });

  testWidgets('a meal opted out of is no place to move food to', (
    tester,
  ) async {
    fakes.home.state = loadedHome(dinner: ['Leves'], snackSharePct: 0);
    await pumpHome(tester, dinner);
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Leves')),
    );
    await tester.pump(const Duration(seconds: 1));
    await finger.moveBy(const Offset(0, 20));
    await tester.pumpAndSettle();
    expect(find.text('Reggeli'), findsOneWidget);
    expect(find.text('Nassolás'), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('an activity is deleted after asking', (tester) async {
    fakes.home.state = loadedHome(
      activities: [
        UserActivityEntity(
          'walk',
          40,
          150,
          DateTime(2026, 12, 29, 8),
          PhysicalActivityEntity.customNamed('Séta'),
        ),
      ],
    );
    await pumpHome(tester, const ActivitiesOfDayScreen());
    await tester.longPress(find.text('Séta'));
    await tester.pumpAndSettle();
    expect(fakes.home.deletedActivities, isEmpty);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(fakes.home.deletedActivities, ['walk']);
  });
}
