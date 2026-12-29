import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/water_intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_export/domain/xlsx_writer.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// All that goes into the spreadsheet, as the app itself knows it.
class SpreadsheetData {
  final UserEntity? user;
  final int? waterGoalMl;
  final int? stepGoal;
  final int dayStartMinutes;
  final List<TrackedDayEntity> days;
  final List<IntakeEntity> intakes;
  final List<UserActivityEntity> activities;
  final List<WeightLogEntity> weights;
  final List<WaterIntakeEntity> water;
  final Map<DateTime, int> steps;
  final List<FastingSessionDBO> fasts;
  final Map<BodyPart, List<BodyReading>> body;
  final Map<BodyPart, double> bodyGoals;
  final List<MealEntity> ownFoods;
  final List<MealEntity> favourites;
  final List<RecipeDBO> recipes;

  const SpreadsheetData({
    this.user,
    this.waterGoalMl,
    this.stepGoal,
    this.dayStartMinutes = 0,
    this.days = const [],
    this.intakes = const [],
    this.activities = const [],
    this.weights = const [],
    this.water = const [],
    this.steps = const {},
    this.fasts = const [],
    this.body = const {},
    this.bodyGoals = const {},
    this.ownFoods = const [],
    this.favourites = const [],
    this.recipes = const [],
  });
}

/// Names that live in the widget layer.
class SpreadsheetNames {
  final S s;
  final String Function(UserActivityEntity activity) activity;
  final String Function(BodyPart part) bodyPart;

  const SpreadsheetNames({
    required this.s,
    required this.activity,
    required this.bodyPart,
  });
}

/// One sheet per topic, newest first. A topic without data gets no sheet.
List<XlsxSheet> buildSpreadsheet(
  SpreadsheetData data,
  SpreadsheetNames names,
  DateTime now,
) => [
  _days(data, names.s),
  _intakes(data, names.s),
  _body(data, names),
  _weights(data, names.s),
  _activities(data, names),
  _water(data, names.s),
  _fasts(data, names.s),
  _foods(names.s.exportSheetOwnFoods, data.ownFoods, names.s),
  _foods(names.s.favouritesLabel, data.favourites, names.s),
  _recipes(data, names.s),
  _profile(data, names, now),
].where((sheet) => sheet.rows.isNotEmpty).toList();

const _date = XlsxFormat.date;
const _whole = XlsxFormat.whole;
const _decimal = XlsxFormat.oneDecimal;

DateTime _day(DateTime moment) =>
    DateTime(moment.year, moment.month, moment.day);

String _capital(String label) =>
    label.isEmpty ? label : label[0].toUpperCase() + label.substring(1);

List<T> _newestFirst<T>(Iterable<T> rows, DateTime Function(T) moment) =>
    rows.toList()..sort((a, b) => moment(b).compareTo(moment(a)));

XlsxSheet _days(SpreadsheetData data, S s) {
  final tracked = {for (final day in data.days) _day(day.day): day};
  final weights = {for (final row in data.weights) _day(row.date): row};
  final water = <DateTime, int>{};
  for (final row in data.water) {
    final day = DayBoundaryCalc.logicalDayOfMinutes(
      row.dateTime,
      data.dayStartMinutes,
    );
    water[_day(day)] = (water[_day(day)] ?? 0) + row.amountMl;
  }
  final all = {
    for (final day in tracked.values)
      if (day.hasConsumed) _day(day.day),
    ...weights.keys,
    ...water.keys,
    ...data.steps.keys,
  };
  final goal = s.goalLabel.toLowerCase();
  return XlsxSheet(
    name: s.exportSheetDays,
    columns: [
      XlsxColumn(s.bodyDateLabel, format: _date),
      XlsxColumn(s.kcalLabel, format: _whole),
      XlsxColumn('${s.kcalLabel} – $goal', format: _whole),
      for (final macro in [s.mealCarbsLabel, s.mealFatLabel, s.mealProteinLabel])
        ...[
          XlsxColumn('$macro (g)', format: _whole, width: 14),
          XlsxColumn('$macro – $goal (g)', format: _whole, width: 14),
        ],
      XlsxColumn('${s.homeWaterLabel} (ml)', format: _whole),
      XlsxColumn(s.stepsLabel, format: _whole),
      XlsxColumn('${s.weightLabel} (kg)', format: _decimal),
    ],
    rows: [
      for (final day in _newestFirst(all, (day) => day))
        [
          day,
          tracked[day]?.caloriesTracked,
          tracked[day]?.calorieGoal,
          tracked[day]?.carbsTracked,
          tracked[day]?.carbsGoal,
          tracked[day]?.fatTracked,
          tracked[day]?.fatGoal,
          tracked[day]?.proteinTracked,
          tracked[day]?.proteinGoal,
          water[day],
          data.steps[day],
          weights[day]?.weightKg,
        ],
    ],
  );
}

XlsxSheet _intakes(SpreadsheetData data, S s) => XlsxSheet(
  name: s.exportSheetMeals,
  columns: [
    XlsxColumn(s.bodyDateLabel, format: _date),
    XlsxColumn(s.exportColumnTime, format: XlsxFormat.time, width: 8),
    XlsxColumn(s.exportColumnMeal),
    XlsxColumn(s.exportColumnFood, width: 36),
    XlsxColumn(s.exportColumnBrand, width: 18),
    XlsxColumn(s.quantityLabel, format: _decimal),
    XlsxColumn(s.unitLabel, width: 8),
    ..._nutrientColumns(s, (label) => label),
    XlsxColumn(s.customMealBarcodeLabel, width: 16),
  ],
  rows: [
    for (final intake in _newestFirst(data.intakes, (row) => row.dateTime))
      [
        _day(intake.dateTime),
        intake.dateTime,
        switch (intake.type) {
          IntakeTypeEntity.breakfast => s.breakfastLabel,
          IntakeTypeEntity.lunch => s.lunchLabel,
          IntakeTypeEntity.dinner => s.dinnerLabel,
          IntakeTypeEntity.snack => s.snackLabel,
        },
        intake.meal.name,
        intake.meal.brands,
        intake.amount,
        intake.meal.mealUnit ?? s.gramMilliliterUnit,
        ..._nutrients(intake.meal.nutriments, intake.amount / 100),
        _barcode(intake.meal),
      ],
  ],
);

/// Own foods without a barcode carry an id the app made up.
String? _barcode(MealEntity meal) {
  final code = meal.code;
  return code != null && RegExp(r'^\d{8,14}$').hasMatch(code) ? code : null;
}

List<XlsxColumn> _nutrientColumns(S s, String Function(String) heading) => [
  XlsxColumn(heading(s.kcalLabel), format: _whole),
  for (final label in [
    s.mealCarbsLabel,
    s.sugarLabel,
    s.mealFatLabel,
    s.saturatedFatLabel,
    s.mealProteinLabel,
    s.fiberLabel,
  ])
    XlsxColumn(
      heading('${_capital(label)} (g)'),
      format: _decimal,
      width: 14,
    ),
  XlsxColumn(
    heading('${_capital(s.sodiumLabel)} (mg)'),
    format: _whole,
    width: 14,
  ),
];

List<double?> _nutrients(MealNutrimentsEntity food, double hundreds) => [
  for (final per100 in [
    food.energyKcal100,
    food.carbohydrates100,
    food.sugars100,
    food.fat100,
    food.saturatedFat100,
    food.proteins100,
    food.fiber100,
    food.sodium100,
  ])
    per100 == null ? null : per100 * hundreds,
];

XlsxSheet _body(SpreadsheetData data, SpreadsheetNames names) {
  final parts = data.body.keys.toList();
  final byDay = <DateTime, Map<BodyPart, double>>{};
  for (final MapEntry(:key, :value) in data.body.entries) {
    for (final (:day, :cm) in value) {
      (byDay[day] ??= {})[key] = cm;
    }
  }
  return XlsxSheet(
    name: names.s.bodyTitle,
    columns: [
      XlsxColumn(names.s.bodyDateLabel, format: _date),
      for (final part in parts)
        XlsxColumn(
          '${names.bodyPart(part)} (${names.s.cmLabel})',
          format: _decimal,
          width: 14,
        ),
    ],
    rows: [
      for (final day in _newestFirst(byDay.keys, (day) => day))
        [day, for (final part in parts) byDay[day]![part]],
    ],
  );
}

XlsxSheet _weights(SpreadsheetData data, S s) => XlsxSheet(
  name: s.weightLabel,
  columns: [
    XlsxColumn(s.bodyDateLabel, format: _date),
    XlsxColumn('${s.weightLabel} (kg)', format: _decimal),
    XlsxColumn(s.exportColumnNote, width: 36),
  ],
  rows: [
    for (final row in _newestFirst(data.weights, (row) => row.date))
      [_day(row.date), row.weightKg, row.note],
  ],
);

XlsxSheet _activities(SpreadsheetData data, SpreadsheetNames names) =>
    XlsxSheet(
      name: names.s.activityLabel,
      columns: [
        XlsxColumn(names.s.bodyDateLabel, format: _date),
        XlsxColumn(names.s.exportColumnTime, format: XlsxFormat.time, width: 8),
        XlsxColumn(names.s.activityLabel, width: 32),
        XlsxColumn(names.s.exportColumnMinutes, format: _whole),
        XlsxColumn(names.s.exportColumnBurned, format: _whole, width: 14),
      ],
      rows: [
        for (final row in _newestFirst(data.activities, (row) => row.date))
          [
            _day(row.date),
            row.date,
            names.activity(row),
            row.duration,
            row.burnedKcal,
          ],
      ],
    );

XlsxSheet _water(SpreadsheetData data, S s) => XlsxSheet(
  name: s.homeWaterLabel,
  columns: [
    XlsxColumn(s.bodyDateLabel, format: _date),
    XlsxColumn(s.exportColumnTime, format: XlsxFormat.time, width: 8),
    XlsxColumn('${s.homeWaterLabel} (ml)', format: _whole),
  ],
  rows: [
    for (final row in _newestFirst(data.water, (row) => row.dateTime))
      [_day(row.dateTime), row.dateTime, row.amountMl],
  ],
);

XlsxSheet _fasts(SpreadsheetData data, S s) => XlsxSheet(
  name: s.exportSheetFasting,
  columns: [
    XlsxColumn(s.exportColumnStart, format: XlsxFormat.dateTime, width: 17),
    XlsxColumn(s.exportColumnEnd, format: XlsxFormat.dateTime, width: 17),
    XlsxColumn(s.exportColumnTargetHours, format: _decimal, width: 15),
    XlsxColumn(s.exportColumnActualHours, format: _decimal, width: 15),
  ],
  rows: [
    for (final row in _newestFirst(data.fasts, (row) => row.startedAt))
      if (row.completedAt ?? row.cancelledAt case final end)
        [
          row.startedAt,
          end,
          row.targetDurationMinutes / 60,
          end == null ? null : end.difference(row.startedAt).inMinutes / 60,
        ],
  ],
);

XlsxSheet _foods(String name, List<MealEntity> foods, S s) => XlsxSheet(
  name: name,
  columns: [
    XlsxColumn(s.exportColumnFood, width: 36),
    XlsxColumn(s.exportColumnBrand, width: 18),
    XlsxColumn(s.customMealBarcodeLabel, width: 16),
    ..._nutrientColumns(s, (label) => '$label / 100 ${s.gramMilliliterUnit}'),
  ],
  rows: [
    for (final food in foods.toList()..sort(_byName))
      [
        food.name,
        food.brands,
        _barcode(food),
        ..._nutrients(food.nutriments, 1),
      ],
  ],
);

int _byName(MealEntity a, MealEntity b) =>
    (a.name ?? '').toLowerCase().compareTo((b.name ?? '').toLowerCase());

/// A row for each ingredient, so that a recipe can be cooked from it.
XlsxSheet _recipes(SpreadsheetData data, S s) => XlsxSheet(
  name: s.recipesLabel,
  columns: [
    XlsxColumn(s.recipeNameLabel, width: 30),
    XlsxColumn(s.exportColumnServings, format: _whole),
    XlsxColumn(s.exportColumnIngredient, width: 36),
    XlsxColumn(s.quantityLabel, format: _decimal),
    XlsxColumn(s.unitLabel, width: 8),
    XlsxColumn(s.kcalLabel, format: _whole),
  ],
  rows: [
    for (final recipe in data.recipes)
      for (final part in recipe.ingredients)
        [
          recipe.name,
          recipe.servingsCount,
          part.snapshotMeal.name,
          part.amount,
          part.unit,
          switch (part.snapshotMeal.nutriments.energyKcal100) {
            null => null,
            final kcal => kcal * part.convertedAmountG / 100,
          },
        ],
  ],
);

XlsxSheet _profile(
  SpreadsheetData data,
  SpreadsheetNames names,
  DateTime now,
) {
  final s = names.s;
  final user = data.user;
  String iso(DateTime day) => day.toIso8601String().substring(0, 10);
  return XlsxSheet(
    name: s.profileLabel,
    columns: [
      XlsxColumn(s.exportColumnItem, width: 30),
      XlsxColumn(s.exportColumnValue, width: 20),
    ],
    rows: [
      [s.exportDateLabel, iso(now)],
      if (user != null) ...[
        [s.exportBirthdayLabel, iso(user.birthday)],
        [
          s.genderLabel,
          switch (user.gender) {
            UserGenderEntity.male => s.genderMaleLabel,
            UserGenderEntity.female => s.genderFemaleLabel,
            UserGenderEntity.nonBinary => s.genderNonBinaryLabel,
          },
        ],
        ['${s.heightLabel} (${s.cmLabel})', user.heightCM],
        ['${s.weightLabel} (kg)', user.weightKG],
        ['${s.profileTargetWeightLabel} (kg)', user.targetWeightKg],
        [
          s.activityLabel,
          switch (user.pal) {
            UserPALEntity.sedentary => s.palSedentaryLabel,
            UserPALEntity.lowActive => s.palLowLActiveLabel,
            UserPALEntity.active => s.palActiveLabel,
            UserPALEntity.veryActive => s.palVeryActiveLabel,
          },
        ],
        [
          s.goalLabel,
          switch (user.goal) {
            UserWeightGoalEntity.loseWeight => s.goalLoseWeight,
            UserWeightGoalEntity.maintainWeight => s.goalMaintainWeight,
            UserWeightGoalEntity.gainWeight => s.goalGainWeight,
          },
        ],
        ['${s.weeklyWeightGoalLabel} (kg)', user.weeklyWeightGoalKg],
      ],
      if (data.waterGoalMl != null)
        ['${s.settingsWaterGoalLabel} (ml)', data.waterGoalMl],
      if (data.stepGoal != null) [s.stepsGoalLabel, data.stepGoal],
      for (final MapEntry(:key, :value) in data.bodyGoals.entries)
        ['${names.bodyPart(key)} – ${s.bodyGoalLabel} (${s.cmLabel})', value],
    ],
  );
}
