import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_product_dto.dart';

/// A hit as search.openfoodfacts.org returned it on 2026-12-29: no
/// `countries_tags`, and the brand behind a language prefix.
Map<String, dynamic> _hit(String code, String name) => {
  'code': code,
  'brands': ['xx:Nádudvari'],
  'countries': ['en:hungary'],
  'nutriments': {'energy-kcal_100g': 206.0},
  'product_name': name,
  '_score': 20.7,
};

void main() {
  group('the live search response', () {
    test('countries are read from `countries`', () {
      final dto = OFFProductDTO.fromJson(_hit('1', 'Tejföl'));
      expect(dto.countries_tags, ['en:hungary']);
    });

    test('`countries_tags` wins where it is present, as in the legacy API', () {
      final dto = OFFProductDTO.fromJson({
        ..._hit('1', 'Tejföl'),
        'countries': 'Magyarország',
        'countries_tags': ['en:hungary', 'en:romania'],
      });
      expect(dto.countries_tags, ['en:hungary', 'en:romania']);
    });

    test('display text in `countries` alone is not taken for tags', () {
      final dto = OFFProductDTO.fromJson({
        ..._hit('1', 'Tejföl'),
        'countries': 'Magyarország',
      });
      expect(dto.countries_tags, isNull);
    });

    test('brands lose their language prefix, and nothing else', () {
      String? brands(Object value) =>
          OFFProductDTO.fromJson({..._hit('1', 'x'), 'brands': value}).brands;

      expect(brands(['xx:Nádudvari', 'hu:Pöttyös']), 'Nádudvari, Pöttyös');
      expect(brands(['Riska']), 'Riska');
      expect(brands('Nádudvari'), 'Nádudvari');
    });
  });
}
