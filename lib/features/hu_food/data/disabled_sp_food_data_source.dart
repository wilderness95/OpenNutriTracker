import 'package:opennutritracker/features/add_meal/data/data_sources/sp_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_food_dto.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_portion_entity.dart';

/// Stands in for [SpFoodDataSource] in a build without a food backend (see
/// `isFoodBackendConfigured`): answers every read with "nothing found"
/// instead of a failed request, so Open Food Facts results, the user's own
/// meals and the search cache show without an error notice beside them.
class DisabledSpFoodDataSource extends SpFoodDataSource {
  @override
  Future<List<SpFoodDTO>> fetchSearchWordResults(
    String searchString, {
    bool forResolution = false,
  }) async => const [];

  @override
  Future<Map<int, String>> fetchPortionLabels(List<int> foodIds) async =>
      const {};

  @override
  Future<Map<int, List<MealPortionEntity>>?> fetchPortions(
    List<int> foodIds,
  ) async => null;
}
