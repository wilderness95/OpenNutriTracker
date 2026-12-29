import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/hu_food/data/disabled_sp_food_data_source.dart';
import 'package:opennutritracker/features/hu_food/data/food_backend_config.dart';

void main() {
  group('isFoodBackendConfigured', () {
    test('is false for the .env.example and CI placeholders', () {
      expect(
        isFoodBackendConfigured(url: 'PROJECT_URL', anonKey: 'ANON_KEY'),
        isFalse,
      );
      expect(
        isFoodBackendConfigured(
          url: 'https://stub.supabase.co',
          anonKey: 'ci-stub',
        ),
        isFalse,
      );
      expect(
        isFoodBackendConfigured(url: 'https://abc.supabase.co', anonKey: ''),
        isFalse,
      );
    });

    test('is true for a real project', () {
      expect(
        isFoodBackendConfigured(
          url: 'https://abcdefgh.supabase.co',
          anonKey: 'eyJhbGciOi',
        ),
        isTrue,
      );
    });
  });

  test('DisabledSpFoodDataSource finds nothing and does not throw', () async {
    final source = DisabledSpFoodDataSource();
    expect(await source.fetchSearchWordResults('tejföl'), isEmpty);
    expect(await source.fetchPortionLabels([1]), isEmpty);
    expect(await source.fetchPortions([1]), isNull);
  });
}
