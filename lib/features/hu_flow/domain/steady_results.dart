import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// Keeps the first results of a search where they are while the rest of its
/// answers come in, so that nothing moves under a finger about to tap.
class SteadyResults {
  /// About as many rows as fit on the screen. Later answers rank right after
  /// them, not at the end of everything the phone found.
  static const kept = 6;

  String? _query;
  List<String> _top = const [];

  /// [ranked], with what an earlier call for the same [query] put first
  /// still first. Without [settled] the phone itself has more to say in a
  /// moment, and the order is not kept yet.
  List<MealEntity> arrange(
    String query,
    List<MealEntity> ranked, {
    bool settled = true,
  }) {
    if (query != _query) reset();
    _query = query;
    final byKey = {for (final meal in ranked) _key(meal): meal};
    final arranged = [
      for (final key in _top) ?byKey.remove(key),
      ...byKey.values,
    ];
    if (settled) {
      _top = [for (final meal in arranged.take(kept)) _key(meal)];
    }
    return arranged;
  }

  /// Forgets the order, for a list that starts over.
  void reset() {
    _query = null;
    _top = const [];
  }

  static String _key(MealEntity meal) =>
      '${meal.source.name}:${meal.code ?? identityHashCode(meal)}';
}
