import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/sp_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_food_dto.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_portion_entity.dart';
import 'package:opennutritracker/features/hu_food/domain/basic_foods.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';

/// Stands in for [SpFoodDataSource] in a build without a food backend (see
/// `isFoodBackendConfigured`): answers from the [BasicFoods] on the phone.
///
/// They have Hungarian names only, so elsewhere it finds nothing, instead of
/// failing the way a missing backend would.
class BasicFoodsDataSource extends SpFoodDataSource {
  static const asset = 'assets/hu_food/basics.tsv.gz';

  final _log = Logger('BasicFoodsDataSource');
  final AssetBundle Function() _bundle;
  Future<BasicFoods>? _foods;

  BasicFoodsDataSource({AssetBundle Function()? bundle})
    : _bundle = bundle ?? (() => rootBundle);

  static bool get applies => FoodCountry.code == 'HU';

  /// Never throws: without a readable list the search goes on without it.
  Future<BasicFoods> load() => _foods ??= _load();

  Future<BasicFoods> _load() async {
    try {
      final data = await _bundle().load(asset);
      return await compute(
        BasicFoods.decode,
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } catch (error, stackTrace) {
      _log.warning('Could not read the basic foods', error, stackTrace);
      return BasicFoods.empty;
    }
  }

  @override
  Future<List<SpFoodDTO>> fetchSearchWordResults(
    String searchString, {
    bool forResolution = false,
  }) async => applies ? (await load()).search(searchString) : const [];

  @override
  Future<Map<int, String>> fetchPortionLabels(List<int> foodIds) async =>
      foodIds.isEmpty ? const {} : (await load()).servingsOf(foodIds);

  @override
  Future<Map<int, List<MealPortionEntity>>?> fetchPortions(
    List<int> foodIds,
  ) async => foodIds.isEmpty ? const {} : (await load()).portionsOf(foodIds);
}
