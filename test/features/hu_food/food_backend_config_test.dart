import 'package:flutter_test/flutter_test.dart';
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
}
