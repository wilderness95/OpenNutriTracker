import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_cubit.dart';

import '../hu_steps/fake_steps.dart';

void main() {
  final may = DateTime(2026, 5, 2);
  final june = DateTime(2026, 6, 2);
  late StepsHiveProvider provider;
  late BodyStore store;
  late BodyCubit cubit;

  setUp(() {
    Hive.init('.');
    provider = StepsHiveProvider();
    store = BodyStore(provider);
    cubit = BodyCubit(store, provider);
  });

  tearDown(() async {
    await cubit.close();
    await Hive.close();
  });

  test('readings come back oldest first, in the order parts are listed', () async {
    await cubit.save(june, {BodyPart.armLeft: 34.04, BodyPart.waist: 88});
    await cubit.save(may, {BodyPart.waist: 92.5});

    expect(cubit.state.readings, {
      BodyPart.waist: [(day: may, cm: 92.5), (day: june, cm: 88.0)],
      BodyPart.armLeft: [(day: june, cm: 34.0)],
    });
    expect(cubit.state.readings.keys.first, BodyPart.waist);
    expect(cubit.state.latest(BodyPart.waist), 88);
    expect(cubit.state.on(BodyPart.waist, may), 92.5);
    expect(cubit.state.on(BodyPart.hips, may), isNull);
  });

  test('a day holds one reading; null takes it away', () async {
    await cubit.save(may.add(const Duration(hours: 9)), {BodyPart.waist: 92});
    await cubit.save(may, {BodyPart.waist: 91});
    expect(cubit.state.readings[BodyPart.waist], [(day: may, cm: 91.0)]);

    await cubit.save(may, {BodyPart.waist: null});
    expect(cubit.state.readings, isEmpty);
  });

  test('the change is from the first to the latest reading', () async {
    await cubit.save(may, {BodyPart.waist: 92.5, BodyPart.hips: 104});
    expect(cubit.state.totalChange, isNull);

    await cubit.save(june, {BodyPart.waist: 88, BodyPart.hips: 104.5});
    expect(changeOf(cubit.state.readings[BodyPart.waist]!), -4.5);
    expect(cubit.state.totalChange, -4);
  });

  test('a goal can be set and removed', () async {
    await cubit.setGoal(BodyPart.waist, 80);
    expect(cubit.state.goals, {BodyPart.waist: 80});
    await cubit.setGoal(BodyPart.waist, null);
    expect(cubit.state.goals, isEmpty);
  });

  test('each profile has its own measurements', () async {
    await cubit.save(may, {BodyPart.waist: 92});
    provider.switchTo('other');
    await cubit.load();
    expect(cubit.state.readings, isEmpty);
  });

  test('its box goes with the profile, and is emptied with all data', () async {
    expect(
      HiveDBProvider.perProfileBoxNames,
      contains(HiveDBProvider.bodyBoxName),
    );

    await cubit.save(may, {BodyPart.waist: 92});
    await store.clear();
    await pumpEventQueue();
    expect(cubit.state.readings, isEmpty);
  });
}
