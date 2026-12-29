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
import 'package:opennutritracker/core/data/data_source/weight_log_data_source.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/custom_activity_template_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';
import 'package:opennutritracker/features/hu_steps/domain/steps_backup.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_data_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../helpers/hive_test_setup.dart';
import 'fake_steps.dart';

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

/// The step history travels in the app's own JSON backup.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final day = DateTime(2026, 5, 23);
  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;
  late StepsStore store;
  late StepsBook book;
  late ExportDataUsecase exporter;
  late ImportDataUsecase importer;

  setUpAll(registerHiveAdaptersOnce);

  setUp(() async {
    Hive.init('.');
    tempDir = Directory.systemTemp.createTempSync('steps_backup_test');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    Future<Box<T>> open<T>(String name) =>
        Hive.openBox<T>('steps_backup_$name', bytes: Uint8List(0));
    final provider = StepsHiveProvider(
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
    );
    final config = ConfigDataSource(provider);
    await config.initializeConfig();
    store = StepsStore(provider);
    book = await store.open();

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
      stepsStore: store,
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
      stepsStore: store,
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

  test('steps and goal come back after a reinstall', () async {
    await book.putDays({day: 6431});
    await book.setGoal(11000);
    final archive = await export();
    await book.clear();

    expect(await import(archive), isTrue);

    expect(book.days, {day: 6431});
    expect(book.goal, 11000);
  });

  test("upstream's own backups, without steps, still import", () async {
    await book.putDays({day: 6431});
    final archive = without(await export(), StepsBackup.jsonFileName);
    expect(await import(archive), isTrue);
    expect(book.days, {day: 6431});
  });

  test('damaged step data is refused before anything is written', () async {
    final archive = without(
      await export(),
      StepsBackup.jsonFileName,
      replacement: '{"goal": 9000, "days": {"2026-05-23": "sok"}}',
    );
    await expectLater(import(archive), throwsA(isA<ExportImportFailure>()));
    expect(book.days, isEmpty);
    expect(book.goal, StepsBook.defaultGoal);
  });
}
