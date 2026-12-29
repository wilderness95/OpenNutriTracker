import 'dart:typed_data';

import 'package:hive_ce/hive.dart';

import 'fake_hive_db_provider.dart';

/// [FakeHiveDBProvider] that also opens boxes by name, as the fork's own
/// features do. In memory, so writes finish under a widget test's fake clock.
class MemoryHiveDBProvider extends FakeHiveDBProvider {
  MemoryHiveDBProvider({
    super.configBox,
    super.userActivityBox,
    super.trackedDayBox,
    super.userBox,
    super.intakeBox,
    super.recipeBox,
    super.customMealBox,
    super.weightLogBox,
    super.customActivityTemplateBox,
    super.favouriteMealBox,
    super.waterIntakeBox,
    super.fastingBox,
  });

  @override
  Future<Box<E>> openScopedBox<E>(String baseName, String suffix) =>
      Hive.openBox<E>('$baseName$suffix', bytes: Uint8List(0));
}
