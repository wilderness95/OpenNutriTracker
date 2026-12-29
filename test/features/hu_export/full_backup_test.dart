import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/favourite_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/tracked_day_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_data_source.dart';
import 'package:opennutritracker/core/data/data_source/weight_log_data_source.dart';
import 'package:opennutritracker/core/data/dbo/calories_profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_gender_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_pal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_weight_goal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/custom_activity_template_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_body/domain/body_backup.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_export/domain/full_backup.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_data_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../helpers/hive_test_setup.dart';
import '../hu_steps/fake_steps.dart';

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this.name, this.uri);

  @override
  final String name;

  @override
  final Uri uri;

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => null;

  @override
  Future<int> length() => File(path!).length();

  @override
  Future<Uint8List> readAsBytes() => File(path!).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() => File(path!).openRead().cast();
}

/// Everything else the app knows about its user travels in the same backup.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final day = DateTime(2026, 5, 23);
  late StepsHiveProvider provider;
  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;
  late BodyStore body;
  late CustomMealDataSource ownFoods;
  late UserDataSource user;
  late ExportDataUsecase exporter;
  late ImportDataUsecase importer;

  setUpAll(registerHiveAdaptersOnce);

  setUp(() async {
    Hive.init('.');
    tempDir = Directory.systemTemp.createTempSync('full_backup_test');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    Future<Box<T>> open<T>(String name) =>
        Hive.openBox<T>('full_backup_$name', bytes: Uint8List(0));
    provider = StepsHiveProvider(
      configBox: await open('config'),
      intakeBox: await open('intake'),
      trackedDayBox: await open('tracked'),
      userActivityBox: await open('activity'),
      recipeBox: await open('recipe'),
      customMealBox: await open('custom_meal'),
      weightLogBox: await open('weight'),
      customActivityTemplateBox: await open('template'),
      favouriteMealBox: await open('favourite'),
      userBox: await open('user'),
      waterIntakeBox: await open('water'),
      fastingBox: await open('fasting'),
    );
    final config = ConfigDataSource(provider);
    await config.initializeConfig();
    body = BodyStore(provider);
    ownFoods = CustomMealDataSource(provider);
    user = UserDataSource(provider);
    final fullBackup = FullBackup(provider, ownFoods, user, body);

    final activities = UserActivityRepository(UserActivityDataSource(provider));
    final intakes = IntakeRepository(IntakeDataSource(provider));
    final trackedDays = TrackedDayRepository(TrackedDayDataSource(provider));
    final recipes = RecipeRepository(RecipeDataSource(provider));
    final weightLog = WeightLogRepository(WeightLogDataSource(provider));
    final templates = CustomActivityTemplateRepository(
      CustomActivityTemplateDataSource(provider),
    );
    final favourites = FavouriteMealRepository(
      FavouriteMealDataSource(provider),
      CustomMealDataSource(provider),
      RecipeDataSource(provider),
    );
    exporter = ExportDataUsecase(
      activities,
      intakes,
      trackedDays,
      recipes,
      CustomMealDataSource(provider),
      weightLog,
      templates,
      ConfigRepository(config),
      favourites,
      fullBackup: fullBackup,
    );
    importer = ImportDataUsecase(
      activities,
      intakes,
      trackedDays,
      recipes,
      weightLog,
      templates,
      ConfigRepository(config),
      favourites,
      pickFile: () async =>
          _PickedFile('backup.zip', File('${tempDir.path}/backup.zip').uri),
      fullBackup: fullBackup,
    );
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPathProvider;
    await Hive.close();
    tempDir.deleteSync(recursive: true);
  });

  Future<Archive> export() => exporter.assembleArchive(
    format: ExportFormat.json,
    userActivityJsonFileName: ExportImportBloc.userActivityJsonFileName,
    userIntakeJsonFileName: ExportImportBloc.userIntakeJsonFileName,
    trackedDayJsonFileName: ExportImportBloc.trackedDayJsonFileName,
    recipeJsonFileName: ExportImportBloc.recipeJsonFileName,
    weightLogJsonFileName: ExportImportBloc.weightLogJsonFileName,
    customActivityTemplateJsonFileName:
        ExportImportBloc.customActivityTemplateJsonFileName,
  );

  Future<bool> import(Archive archive) {
    File(
      '${tempDir.path}/backup.zip',
    ).writeAsBytesSync(ZipEncoder().encode(archive));
    return importer.importData(
      ExportImportBloc.userActivityJsonFileName,
      ExportImportBloc.userIntakeJsonFileName,
      ExportImportBloc.trackedDayJsonFileName,
      ExportImportBloc.recipeJsonFileName,
      ExportImportBloc.weightLogJsonFileName,
      ExportImportBloc.customActivityTemplateJsonFileName,
    );
  }

  Archive without(Archive archive, String name, {String? replacement}) {
    final copy = Archive();
    for (final file in archive.files) {
      if (file.name != name) copy.addFile(file);
    }
    if (replacement != null) {
      final bytes = utf8.encode(replacement);
      copy.addFile(ArchiveFile(name, bytes.length, bytes));
    }
    return copy;
  }

  UserDBO someone({double weight = 84.2}) => UserDBO(
    birthday: DateTime(1990, 3, 14),
    heightCM: 181,
    weightKG: weight,
    gender: UserGenderDBO.nonBinary,
    goal: UserWeightGoalDBO.loseWeight,
    pal: UserPALDBO.lowActive,
    weeklyWeightGoalKg: 0.4,
    caloriesProfile: CaloriesProfileDBO.averaged,
    targetWeightKg: 78,
    caloriesTaperEnabled: true,
  );

  FastingSessionDBO fast(String id, {bool ended = true}) => FastingSessionDBO(
    id: id,
    startedAt: day,
    targetDurationMinutes: 960,
    completedAt: ended ? day.add(const Duration(hours: 16)) : null,
  );

  MealDBO goulash(double kcal) => MealDBO(
    code: 'own-1',
    name: 'Gulyás',
    brands: null,
    url: null,
    thumbnailImageUrl: null,
    mainImageUrl: null,
    mealQuantity: null,
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: null,
    servingSize: null,
    source: MealSourceDBO.custom,
    nutriments: MealNutrimentsDBO(
      energyKcal100: kcal,
      carbohydrates100: 6,
      fat100: 4,
      proteins100: 7,
      sugars100: null,
      saturatedFat100: null,
      fiber100: null,
    ),
  );

  Future<void> fill() async {
    await provider.waterIntakeBox.put(
      'w1',
      WaterIntakeDBO(id: 'w1', dateTime: day, amountMl: 300),
    );
    await provider.fastingBox.put('f1', fast('f1'));
    await ownFoods.saveCustomMeal(goulash(95));
    await user.saveUserData(someone());
    await body.restore(
      goals: {BodyPart.waist: 80},
      readings: {
        BodyPart.waist: [(day: day, cm: 92.5)],
      },
    );
  }

  Future<void> wipe() async {
    await provider.waterIntakeBox.clear();
    await provider.fastingBox.clear();
    await provider.customMealBox.clear();
    await provider.userBox.clear();
    await provider.weightLogBox.clear();
    await body.clear();
  }

  test('everything comes back on another phone', () async {
    await fill();
    final archive = await export();
    await wipe();

    expect(await import(archive), isTrue);
    expect(provider.waterIntakeBox.get('w1')!.amountMl, 300);
    expect(provider.waterIntakeBox.get('w1')!.dateTime, day);
    expect(
      provider.fastingBox.get('f1')!.completedAt,
      day.add(const Duration(hours: 16)),
    );
    expect(ownFoods.getAllCustomMeals().single.name, 'Gulyás');
    final book = await body.open();
    expect(book.goals, {BodyPart.waist: 80});
    expect(book.readings, {
      BodyPart.waist: [(day: day, cm: 92.5)],
    });
    final restored = await user.getUserData();
    expect(restored.birthday, DateTime(1990, 3, 14));
    expect(restored.heightCM, 181);
    expect(restored.weightKG, 84.2);
    expect(restored.gender, UserGenderDBO.nonBinary);
    expect(restored.goal, UserWeightGoalDBO.loseWeight);
    expect(restored.pal, UserPALDBO.lowActive);
    expect(restored.weeklyWeightGoalKg, 0.4);
    expect(restored.caloriesProfile, CaloriesProfileDBO.averaged);
    expect(restored.targetWeightKg, 78);
    expect(restored.caloriesTaperEnabled, isTrue);
  });

  test('what was added since the backup stays', () async {
    await fill();
    final archive = await export();
    await provider.waterIntakeBox.put(
      'w2',
      WaterIntakeDBO(id: 'w2', dateTime: day, amountMl: 500),
    );
    await body.restore(
      goals: {},
      readings: {
        BodyPart.hips: [(day: day, cm: 104)],
      },
    );
    await provider.fastingBox.put('now', fast('now', ended: false));

    expect(await import(archive), isTrue);
    expect(provider.waterIntakeBox.keys, unorderedEquals(['w1', 'w2']));
    expect(provider.fastingBox.keys, unorderedEquals(['f1', 'now']));
    expect(
      (await body.open()).readings.keys,
      unorderedEquals([BodyPart.waist, BodyPart.hips]),
    );
    expect(ownFoods.getAllCustomMeals(), hasLength(1));
  });

  test('a fast running in the backup does not join one running here', () async {
    await fill();
    await provider.fastingBox.put('old', fast('old', ended: false));
    final archive = await export();
    await provider.fastingBox.clear();
    await provider.fastingBox.put('now', fast('now', ended: false));

    expect(await import(archive), isTrue);
    expect(provider.fastingBox.keys, unorderedEquals(['f1', 'now']));
  });

  test('the newest weighing counts, not the one in the backup', () async {
    await fill();
    final archive = await export();
    await provider.weightLogBox.put(
      '2026-06-01',
      WeightLogDBO(date: DateTime(2026, 6), weightKg: 81.7),
    );

    expect(await import(archive), isTrue);
    expect((await user.getUserData()).weightKG, 81.7);
  });

  test('a backup from upstream, without these files, still imports', () async {
    await fill();
    var archive = await export();
    for (final name in [
      FullBackup.waterFileName,
      FullBackup.fastingFileName,
      FullBackup.ownFoodsFileName,
      FullBackup.profileFileName,
      BodyBackup.jsonFileName,
    ]) {
      expect(archive.findFile(name), isNotNull, reason: name);
      archive = without(archive, name);
    }

    expect(await import(archive), isTrue);
    expect(provider.waterIntakeBox.length, 1);
    expect((await user.getUserData()).heightCM, 181);
  });

  for (final (name, damaged) in [
    (FullBackup.waterFileName, '[{"id": "w1"}]'),
    (FullBackup.fastingFileName, '{'),
    (FullBackup.ownFoodsFileName, '{"name": "x"}'),
    (FullBackup.profileFileName, '{"birthday": "1990-03-14", "heightCm": 9e9}'),
    (
      BodyBackup.jsonFileName,
      '{"goals": {}, "readings": {"waist": {"2026-05-23": 1}}}',
    ),
  ]) {
    test('a damaged $name is refused before anything is written', () async {
      await fill();
      final archive = without(await export(), name, replacement: damaged);
      await wipe();

      await expectLater(
        import(archive),
        throwsA(
          isA<ExportImportFailure>().having(
            (e) => e.reason,
            'reason',
            ExportImportFailureReason.unreadableOrWrongFormat,
          ),
        ),
      );
      expect(provider.waterIntakeBox.isEmpty, isTrue);
      expect(provider.fastingBox.isEmpty, isTrue);
      expect(provider.customMealBox.isEmpty, isTrue);
      expect(provider.userBox.isEmpty, isTrue);
      expect((await body.open()).readings, isEmpty);
    });
  }

  test('a part only a newer version measures is skipped', () async {
    final backup = BodyBackup.fromJson({
      'goals': {'wrist': 16},
      'readings': {
        'wrist': {'2026-05-23': 17},
        'waist': {'2026-05-23': 92},
      },
    });
    expect(backup.goals, isEmpty);
    expect(backup.readings.keys, [BodyPart.waist]);
  });
}
