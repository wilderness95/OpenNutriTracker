import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_data_source.dart';
import 'package:opennutritracker/core/data/dbo/calories_profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_gender_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_pal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_weight_goal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/utils/extensions.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/off_micronutrient_repair.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_body/domain/body_backup.dart';

/// Everything about the user that upstream's JSON export leaves out: water,
/// fasting, the own-food library, the profile, and this fork's body
/// measurements. Each is a file of its own in the same archive, so upstream's
/// own app still reads the rest.
///
/// Settings of the app itself (theme, language, units, reminders) stay with
/// the phone, as in upstream.
class FullBackup {
  static const waterFileName = 'hu_water.json';
  static const fastingFileName = 'hu_fasting.json';
  static const ownFoodsFileName = 'hu_own_foods.json';
  static const profileFileName = 'hu_profile.json';

  final HiveDBProvider _db;
  final CustomMealDataSource _ownFoods;
  final UserDataSource _user;
  final BodyStore _body;

  const FullBackup(this._db, this._ownFoods, this._user, this._body);

  /// File name to JSON value.
  Future<Map<String, Object?>> read() async => {
    waterFileName: [for (final row in _db.waterIntakeBox.values) row.toJson()],
    fastingFileName: [for (final row in _db.fastingBox.values) row.toJson()],
    ownFoodsFileName: [
      for (final meal in _ownFoods.getAllCustomMeals()) meal.toJson(),
    ],
    if (await _user.hasUserData())
      profileFileName: _userToJson(await _user.getUserData()),
    BodyBackup.jsonFileName: (await BodyBackup.read(_body)).toJson(),
  };

  /// Checks what an archive holds of these files, without writing anything.
  ///
  /// [decode] hands a file's content to `parse` and returns what that made of
  /// it, or null when the archive lacks the file. The returned function does
  /// the writing; the weight log has to be restored before it.
  Future<void> Function() prepareRestore(
    T? Function<T>(String fileName, T Function(Object? json) parse) decode,
  ) {
    final water = decode(
      waterFileName,
      (json) => _rows(json, WaterIntakeDBO.fromJson),
    );
    final fasting = decode(
      fastingFileName,
      (json) => _rows(json, FastingSessionDBO.fromJson),
    );
    final ownFoods = decode(
      ownFoodsFileName,
      (json) => _rows(
        json,
        MealDBO.fromJson,
      ).map(OffMicronutrientRepair.repairMeal).toList(),
    );
    final user = decode(profileFileName, _userFromJson);
    final body = decode(BodyBackup.jsonFileName, BodyBackup.fromJson);

    return () async {
      if (water != null) {
        await _db.waterIntakeBox.putAll({for (final row in water) row.id: row});
      }
      if (fasting != null) {
        // A fast that is running on this phone goes on. Another one from the
        // backup next to it would make two.
        final running = _db.fastingBox.values.where(_isRunning).firstOrNull;
        await _db.fastingBox.putAll({
          for (final row in fasting)
            if (running == null || row.id == running.id || !_isRunning(row))
              row.id: row,
        });
      }
      for (final meal in ownFoods ?? const <MealDBO>[]) {
        await _ownFoods.saveCustomMeal(meal);
      }
      if (body != null) await body.restore(_body);
      if (user != null) {
        // The scale may have been used since the backup was made.
        final weights = _db.weightLogBox.values.toList()
          ..sort((a, b) => a.date.compareTo(b.date));
        if (weights.isNotEmpty) user.weightKG = weights.last.weightKg;
        await _user.saveUserData(user);
      }
    };
  }

  static bool _isRunning(FastingSessionDBO session) =>
      session.completedAt == null && session.cancelledAt == null;

  static List<T> _rows<T>(
    Object? json,
    T Function(Map<String, dynamic>) fromJson,
  ) => [
    for (final row in json as List) fromJson(row as Map<String, dynamic>),
  ];

  static Map<String, dynamic> _userToJson(UserDBO user) => {
    'version': 1,
    'birthday': user.birthday.toParsedDay(),
    'heightCm': user.heightCM,
    'weightKg': user.weightKG,
    'targetWeightKg': user.targetWeightKg,
    'gender': user.gender.name,
    'activityLevel': user.pal.name,
    'goal': user.goal.name,
    'weeklyWeightGoalKg': user.weeklyWeightGoalKg,
    'caloriesProfile': user.caloriesProfile?.name,
    'caloriesTaperEnabled': user.caloriesTaperEnabled,
  };

  /// Throws on anything [_userToJson] would not have written: the calorie
  /// goal is calculated from these.
  static UserDBO _userFromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    double number(String key, double min, double max) {
      final value = (map[key] as num).toDouble();
      if (value < min || value > max) {
        throw FormatException('Out of range: $key', '$value');
      }
      return value;
    }

    double? optional(String key, double min, double max) =>
        map[key] == null ? null : number(key, min, max);

    final birthday = DateTime.parse(map['birthday'] as String);
    if (birthday.year < 1900 || birthday.isAfter(DateTime.now())) {
      throw FormatException('Not a birthday', map['birthday']);
    }
    final caloriesProfile = map['caloriesProfile'] as String?;
    return UserDBO(
      birthday: birthday,
      heightCM: number('heightCm', 50, 300),
      weightKG: number('weightKg', 1, 1000),
      targetWeightKg: optional('targetWeightKg', 1, 1000),
      gender: UserGenderDBO.values.byName(map['gender'] as String),
      pal: UserPALDBO.values.byName(map['activityLevel'] as String),
      goal: UserWeightGoalDBO.values.byName(map['goal'] as String),
      weeklyWeightGoalKg: optional('weeklyWeightGoalKg', -10, 10),
      caloriesProfile: caloriesProfile == null
          ? null
          : CaloriesProfileDBO.values.byName(caloriesProfile),
      caloriesTaperEnabled: map['caloriesTaperEnabled'] as bool,
    );
  }
}
