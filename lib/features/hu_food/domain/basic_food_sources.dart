/// Where the values of the basic foods come from: `SpFoodDTO.source` codes and
/// what the app shows for them.
///
/// Codes of their own instead of upstream's `bls`, whose switch starts off
/// outside the German-speaking countries and would hide them.
abstract final class BasicFoodSources {
  /// A food with the values of the German food table.
  static const food = 'hu_basic';

  /// A food that table lacks, with what the packages of such products state.
  static const labelled = 'hu_label';

  /// A dish with values calculated from a recipe and that table.
  static const dish = 'hu_dish';

  static const _table = 'Bundeslebensmittelschlüssel (BLS)';
  static const names = {
    food: _table,
    labelled: 'Open Food Facts',
    dish: _table,
  };
  static const shortNames = {food: 'BLS', labelled: 'Címke', dish: 'Recept'};
  static const websites = {
    food: 'https://www.blsdb.de',
    labelled: 'https://hu.openfoodfacts.org',
    dish: 'https://www.blsdb.de',
  };
}
