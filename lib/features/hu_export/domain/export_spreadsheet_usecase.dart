import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:meta/meta.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/user_repository.dart';
import 'package:opennutritracker/core/data/repository/water_intake_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/utils/export_write_verifier.dart';
import 'package:opennutritracker/core/utils/extensions.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/fasting/data/data_source/fasting_data_source.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_export/domain/spreadsheet_builder.dart';
import 'package:opennutritracker/features/hu_export/domain/xlsx_writer.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';

/// Saves everything the active profile recorded as an Excel workbook.
class ExportSpreadsheetUsecase {
  final ConfigRepository _config;
  final UserRepository _user;
  final TrackedDayRepository _days;
  final IntakeRepository _intakes;
  final UserActivityRepository _activities;
  final WeightLogRepository _weights;
  final WaterIntakeRepository _water;
  final FastingDataSource _fasts;
  final CustomMealDataSource _ownFoods;
  final FavouriteMealRepository _favourites;
  final RecipeRepository _recipes;
  final StepsStore _steps;
  final BodyStore _body;

  const ExportSpreadsheetUsecase(
    this._config,
    this._user,
    this._days,
    this._intakes,
    this._activities,
    this._weights,
    this._water,
    this._fasts,
    this._ownFoods,
    this._favourites,
    this._recipes,
    this._steps,
    this._body,
  );

  /// Returns false when the save dialog was dismissed.
  Future<bool> export(SpreadsheetNames names) async {
    final now = DateTime.now();
    final bytes = writeXlsx(buildSpreadsheet(await collect(), names, now));
    final name = 'kalorianaplo-${now.toParsedDay()}.xlsx';
    return ExportImportFailure.guard(
      ExportImportFailureReason.writeFailed,
      'Could not save $name',
      () async {
        final path = await FilePicker.saveFile(
          fileName: name,
          type: FileType.custom,
          allowedExtensions: ['xlsx'],
          bytes: Uint8List.fromList(bytes),
        );
        if (path == null) return false;
        ExportWriteVerifier.verify(path, bytes.length);
        return true;
      },
    );
  }

  // Under the lock, so that a profile switch halfway cannot mix two people.
  @visibleForTesting
  Future<SpreadsheetData> collect() => withTrackedDayLock(() async {
    final config = await _config.getConfig();
    final user = await _user.hasUserData() ? await _user.getUserData() : null;
    final steps = await _steps.open();
    final body = await _body.open();
    return SpreadsheetData(
      user: user,
      waterGoalMl: user == null
          ? config.dailyWaterGoalMl
          : config.effectiveDailyWaterGoalMl(
              user.gender,
              caloriesProfile: user.caloriesProfile,
            ),
      stepGoal: steps.enabled ? steps.goal : null,
      dayStartMinutes: config.dayStartOffsetTotalMinutes,
      days: [
        for (final day in await _days.getAllTrackedDaysDBO())
          TrackedDayEntity.fromTrackedDayDBO(day),
      ],
      intakes: [
        for (final intake in await _intakes.getAllIntakesDBO())
          IntakeEntity.fromIntakeDBO(intake),
      ],
      activities: [
        for (final activity in await _activities.getAllUserActivityDBO())
          UserActivityEntity.fromUserActivityDBO(activity),
      ],
      weights: await _weights.getAllEntries(),
      water: await _water.getAllEntries(),
      steps: steps.days,
      fasts: await _fasts.allSessions(),
      body: body.readings,
      bodyGoals: body.goals,
      ownFoods: [
        for (final meal in _ownFoods.getAllCustomMeals())
          MealEntity.fromMealDBO(meal),
      ],
      favourites: await _favourites.getAllFavourites(),
      recipes: _recipes.getAllRecipesDBO(),
    );
  });
}
