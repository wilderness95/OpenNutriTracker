import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/physical_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/water_intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_export/domain/spreadsheet_builder.dart';
import 'package:opennutritracker/features/hu_export/domain/xlsx_writer.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../fixture/user_entity_fixtures.dart';

void main() {
  final monday = DateTime(2026, 5, 25);
  final names = SpreadsheetNames(
    s: lookupS(const Locale('hu')),
    activity: (activity) => activity.physicalActivityEntity.specificActivity,
    bodyPart: (part) => part.name,
  );
  const curd = MealEntity(
    code: '5998200450101',
    name: '=1+1 & "Tejföl" <20%>',
    brands: 'Alföldi',
    url: null,
    mealQuantity: null,
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: null,
    servingSize: null,
    source: MealSourceEntity.off,
    nutriments: MealNutrimentsEntity(
      energyKcal100: 207,
      carbohydrates100: 3.4,
      fat100: 20,
      proteins100: 2.8,
      sugars100: 3.4,
      saturatedFat100: 12.1,
      fiber100: null,
      sodium100: 40,
    ),
  );
  final data = SpreadsheetData(
    user: UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight,
    waterGoalMl: 2000,
    stepGoal: 8000,
    dayStartMinutes: 4 * 60,
    days: [
      TrackedDayEntity(
        day: monday,
        calorieGoal: 2000,
        caloriesTracked: 1621,
        carbsGoal: 250,
        carbsTracked: 180,
      ),
      // Goals only: nothing was eaten or drunk, so it is no row.
      TrackedDayEntity(
        day: DateTime(2026, 5, 1),
        calorieGoal: 2000,
        caloriesTracked: 0,
      ),
    ],
    intakes: [
      IntakeEntity(
        id: '1',
        unit: 'g',
        amount: 150,
        type: IntakeTypeEntity.dinner,
        meal: curd,
        dateTime: DateTime(2026, 5, 25, 19, 30),
      ),
    ],
    activities: [
      UserActivityEntity(
        'a',
        45,
        320,
        monday.add(const Duration(hours: 7)),
        PhysicalActivityEntity.customNamed('Séta'),
      ),
    ],
    weights: [WeightLogEntity(date: monday, weightKg: 84.2, note: 'reggel')],
    water: [
      WaterIntakeEntity(
        id: 'w',
        dateTime: DateTime(2026, 5, 25, 9),
        amountMl: 300,
      ),
      // Past midnight, but the day starts at four.
      WaterIntakeEntity(
        id: 'w2',
        dateTime: DateTime(2026, 5, 26, 1),
        amountMl: 200,
      ),
    ],
    steps: {monday: 6431, monday.subtract(const Duration(days: 1)): 9000},
    fasts: [
      FastingSessionDBO(
        id: 'f',
        startedAt: DateTime(2026, 5, 24, 20),
        targetDurationMinutes: 960,
        completedAt: DateTime(2026, 5, 25, 11),
      ),
    ],
    body: {
      BodyPart.waist: [
        (day: DateTime(2026, 4, 25), cm: 92.5),
        (day: monday, cm: 88),
      ],
      BodyPart.hips: [(day: monday, cm: 104)],
    },
    bodyGoals: {BodyPart.waist: 80},
    ownFoods: [curd],
  );

  XlsxSheet sheet(String name) => buildSpreadsheet(
    data,
    names,
    monday,
  ).singleWhere((sheet) => sheet.name == name);

  test('a day brings together food, water, steps and weight', () {
    expect(sheet('Napok').rows, [
      [
        monday, 1621.0, 2000.0, 180.0, 250.0, null, null, null, null, //
        500, 6431, 84.2,
      ],
      [
        DateTime(2026, 5, 24), null, null, null, null, null, null, null, null,
        null, 9000, null, //
      ],
    ]);
  });

  test('the food diary holds what was eaten, not what 100 g has', () {
    final diary = sheet('Étkezések');
    final row = diary.rows.single;
    Object? cell(String title) =>
        row[diary.columns.indexWhere((column) => column.title == title)];
    expect(cell('Étkezés'), 'Vacsora');
    expect(cell('Mennyiség'), 150);
    expect(cell('kcal'), closeTo(310.5, 0.001));
    expect(cell('Zsír (g)'), closeTo(30, 0.001));
    expect(cell('Nátrium (mg)'), closeTo(60, 0.001));
    expect(cell('Rost (g)'), isNull);
    expect(cell('Vonalkód'), '5998200450101');
  });

  test('measurements of one day stand in one row', () {
    expect(sheet('Testméretek').rows, [
      [monday, 88.0, 104.0],
      [DateTime(2026, 4, 25), 92.5, null],
    ]);
  });

  test('every row is as wide as its headings', () {
    final sheets = buildSpreadsheet(data, names, monday);
    expect(sheets.map((sheet) => sheet.name), [
      'Napok',
      'Étkezések',
      'Testméretek',
      'Súly',
      'Tevékenység',
      'Víz',
      'Böjt',
      'Saját ételek',
      'Profil',
    ]);
    for (final sheet in sheets) {
      for (final row in sheet.rows) {
        expect(row, hasLength(sheet.columns.length), reason: sheet.name);
      }
    }
  });

  test('the workbook says exactly what it was given', () {
    final bytes = writeXlsx(buildSpreadsheet(data, names, monday));
    // For opening it in a real spreadsheet program by hand.
    final copy = Platform.environment['XLSX_COPY'];
    if (copy != null) File(copy).writeAsBytesSync(bytes);

    final archive = ZipDecoder().decodeBytes(bytes);
    String file(String name) =>
        utf8.decode(archive.findFile(name)!.content as List<int>);
    expect(file('xl/workbook.xml'), contains('<sheet name="Napok"'));
    final diary = file('xl/worksheets/sheet2.xml');
    // Text, so no formula, and safe inside XML.
    expect(
      diary,
      contains('=1+1 &amp; &quot;Tejföl&quot; &lt;20%&gt;</t></is></c>'),
    );
    // 25 May 2026, 19:30.
    expect(diary, contains('<v>46167.8125</v>'));
  });

  test('names Excel would refuse are made fit', () {
    XlsxSheet named(String name) =>
        XlsxSheet(name: name, columns: const [XlsxColumn('A')], rows: const []);
    final archive = ZipDecoder().decodeBytes(
      writeXlsx([named('a/b'), named('A:B'), named('x' * 40)]),
    );
    final workbook = utf8.decode(
      archive.findFile('xl/workbook.xml')!.content as List<int>,
    );
    expect(workbook, contains('name="a b"'));
    expect(workbook, contains('name="A B 2"'));
    expect(workbook, contains('name="${'x' * 28}"'));
  });
}
