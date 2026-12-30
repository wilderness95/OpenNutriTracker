import 'dart:async';

import 'package:logging/logging.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/hu_food/data/basic_foods_data_source.dart';
import 'package:opennutritracker/features/hu_food/data/product_catalog_store.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:opennutritracker/features/hu_food/domain/weighed_barcode.dart';

/// Puts the products sold in Hungary, kept on the phone, in front of what
/// Open Food Facts answers, and gets by on them when it does not answer.
class HuProductsRepository extends ProductsRepository {
  /// How long a search that already has local matches waits for the rest.
  static const _patience = Duration(seconds: 4);

  final _log = Logger('HuProductsRepository');
  final ProductCatalogStore _catalogs;

  /// Whether the unbranded foods come from the phone too.
  final bool foodsOnPhone;

  HuProductsRepository(super.offDataSource, super.spDataSource, this._catalogs)
    : foodsOnPhone = spDataSource is BasicFoodsDataSource;

  /// The list only helps those who shop in Hungary.
  static bool get _applies => FoodCountry.code == 'HU';

  /// What the phone's own list answers, without the network. Null where that
  /// list is not used.
  Future<List<MealEntity>?> searchOnPhone(String searchString) async =>
      _applies ? (await _catalogs.load()).search(searchString) : null;

  @override
  Future<List<MealEntity>> getOFFProductsByString(String searchString) async {
    if (!_applies) return super.getOFFProductsByString(searchString);
    // Started first, so that reading the list costs no extra time.
    final online = super.getOFFProductsByString(searchString)..ignore();
    final local = (await _catalogs.load()).search(searchString);
    unawaited(_catalogs.updateIfDue());
    if (local.isEmpty) return online;
    try {
      final codes = {for (final meal in local) meal.code};
      return [
        ...local,
        for (final meal in await online.timeout(_patience))
          if (!codes.contains(meal.code)) meal,
      ];
    } catch (error) {
      _log.info('Only local products for this search: $error');
      return local;
    }
  }

  /// The product a scan can show at once; its page then fetches the current
  /// record like that of any search result.
  ///
  /// Of goods sold by weight it is another package, when this very one is not
  /// on the list.
  Future<MealEntity?> getLocalProduct(String barcode) async {
    if (!_applies) return null;
    final catalog = await _catalogs.load();
    final weighed = WeighedBarcode.parse(barcode.trim());
    return catalog.byBarcode(barcode) ??
        (weighed == null ? null : catalog.byWeighedBarcode(weighed));
  }
}
