import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';

/// Keeps [FoodCountry]'s two settings on the device, for every profile.
///
/// In a box of its own rather than in `ConfigDBO`: upstream numbers that
/// type's Hive fields, and a number both projects hand out would misread
/// stored settings after a merge.
class FoodCountryStore {
  static const boxName = 'HuFoodCountryBox';
  static const _countryKey = 'country';
  static const _onlyLocalKey = 'onlyLocal';

  final HiveDBProvider _db;

  FoodCountryStore(this._db);

  Future<Box<String>> _box() => _db.openScopedBox<String>(boxName, '');

  Future<void> load() async {
    final box = await _box();
    FoodCountry.apply(
      selected: box.get(_countryKey),
      onlyLocal: box.get(_onlyLocalKey) == 'true',
    );
  }

  Future<void> setCountry(String? code) async {
    FoodCountry.apply(selected: code, onlyLocal: FoodCountry.onlyLocal);
    final box = await _box();
    if (code == null) {
      await box.delete(_countryKey);
    } else {
      await box.put(_countryKey, code);
    }
  }

  Future<void> setOnlyLocal(bool value) async {
    FoodCountry.apply(selected: FoodCountry.selected, onlyLocal: value);
    await (await _box()).put(_onlyLocalKey, '$value');
  }
}
