import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:opennutritracker/features/scanner/util/barcode_check_digit.dart';

/// A barcode printed by the scale of a shop or a packer: on goods sold by
/// weight every package has another one, though it is the same product.
///
/// Hungarian ones are two digits for the kind, five for the product, five for
/// the weight in grams (or, on SPAR's bakery goods, the price), and the check
/// digit: `28 89366 00720 9` and `28 89366 00850 3` are two packages of one
/// salmon fillet, of 720 and 850 g. Read off the 90 such products on the list
/// from Open Food Facts, where the weight fits those that state one.
class WeighedBarcode {
  static const _withWeight = {'23', '27', '28', '29'};
  static const _withPrice = {'25'};

  /// A wheel of cheese; more is a number that means something else.
  static const _heaviest = 10000;

  /// The digits every package of the product has in common.
  final String product;

  /// What is in the package, when the barcode tells.
  final double? grams;

  const WeighedBarcode._(this.product, this.grams);

  /// Null for a barcode that is the same on every package, and outside
  /// Hungary, where shops share out these digits differently.
  static WeighedBarcode? parse(String? barcode) {
    if (FoodCountry.code != 'HU' ||
        barcode == null ||
        barcode.length != 13 ||
        !isValidBarcodeCheckDigit(barcode)) {
      return null;
    }
    final kind = barcode.substring(0, 2);
    final product = barcode.substring(0, 7);
    final number = int.parse(barcode.substring(7, 12));
    if (number == 0) return null;
    if (_withPrice.contains(kind)) return WeighedBarcode._(product, null);
    return _withWeight.contains(kind) && number <= _heaviest
        ? WeighedBarcode._(product, number.toDouble())
        : null;
  }

  /// Whether [barcode] is on a package of the same product.
  bool isOn(String? barcode) => parse(barcode)?.product == product;
}
