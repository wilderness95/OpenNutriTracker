import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/hu_flow/domain/steady_results.dart';

MealEntity _meal(String code) => MealEntity(
  code: code,
  name: code,
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: MealSourceEntity.off,
);

List<MealEntity> _meals(String codes) => [
  for (final code in codes.split('')) _meal(code),
];

String _codes(List<MealEntity> meals) => [for (final m in meals) m.code].join();

void main() {
  late SteadyResults steady;
  setUp(() => steady = SteadyResults());

  String arrange(String query, String ranked) =>
      _codes(steady.arrange(query, _meals(ranked)));

  test('the rows on screen stay, better late ones come right below', () {
    expect(arrange('tej', 'abcdefgh'), 'abcdefgh');
    expect(arrange('tej', 'XaYbcdefgh'), 'abcdefXYgh');
    // Also on the next rebuild and the next late answer.
    expect(arrange('tej', 'ZXaYbcdefgh'), 'abcdefZXYgh');
  });

  test('a short list only grows', () {
    expect(arrange('tej', 'ab'), 'ab');
    expect(arrange('tej', 'XbaY'), 'abXY');
    expect(arrange('tej', 'ZYXba'), 'abXYZ');
  });

  test('another query or a restart ranks anew', () {
    arrange('tej', 'abc');
    expect(arrange('tejf', 'cXa'), 'cXa');
    steady.reset();
    expect(arrange('tejf', 'aXc'), 'aXc');
  });

  test('the order waits for the rest of what the phone knows', () {
    steady.arrange('tej', _meals('abc'), settled: false);
    expect(arrange('tej', 'Xabc'), 'Xabc');
    expect(arrange('tej', 'YXabc'), 'XabcY');
  });

  test('a row the full answer no longer has goes', () {
    arrange('tej', 'abc');
    expect(arrange('tej', 'Xca'), 'acX');
  });
}
