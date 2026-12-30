import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/hu_food/domain/hungarian_food_emoji.dart';

void main() {
  test('a food gets the picture of what it is, not of what is in it', () {
    const expected = {
      'Zöldségleves': '🍲',
      'Húsleves zöldséggel, tésztával': '🍲',
      'Almás pite': '🥧',
      'Tejfölös uborkasaláta': '🥗',
      'Burgonya (krumpli), főtt': '🥔',
      'Édesburgonya, nyers': '🍠',
      'Fokhagyma': '🧄',
      'Vöröshagyma': '🧅',
      'Zöldpaprika': '🫑',
      'Paprikapor': '🌿',
      'Sárgadinnye': '🍈',
      'Tehéntej, 2,8%': '🥛',
      'Tojás, főtt': '🥚',
      'Disznósajt': '🍖',
      'Teavaj (vaj)': '🧈',
    };
    for (final MapEntry(key: name, value: emoji) in expected.entries) {
      expect(hungarianFoodEmoji(name), emoji, reason: name);
    }
  });

  test('a short word counts only on its own', () {
    expect(hungarianFoodEmoji('Só'), '🧂');
    expect(hungarianFoodEmoji('Borsó-só keverék'), '🧂');
    expect(hungarianFoodEmoji('Borsmenta'), isNull);
    expect(hungarianFoodEmoji(''), isNull);
  });
}
