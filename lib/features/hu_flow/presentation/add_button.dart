import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/meal_type_suggester.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/hu_flow/presentation/haptics.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The main screen's +. A tap goes straight to the food search, for the meal
/// the clock suggests; the title there changes the meal and leads to the
/// rest. A long press opens the sheet with everything that can be added.
class AddButton extends StatelessWidget {
  final VoidCallback onLongPress;

  const AddButton({super.key, required this.onLongPress});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPress: () {
      Haptics.tick();
      onLongPress();
    },
    // No tooltip: it would answer the long press instead.
    child: FloatingActionButton(
      onPressed: () => _openSearch(context),
      child: Icon(Icons.add, size: 30, semanticLabel: S.of(context).addLabel),
    ),
  );

  Future<void> _openSearch(BuildContext context) async {
    final config = await locator<GetConfigUsecase>().getConfig();
    if (!context.mounted) return;
    final now = DateTime.now();
    final meal = MealTypeSuggester.suggestFromTime(
      now,
      mealSharesPct: config.mealKcalSharesPct,
    );
    Navigator.of(context).pushNamed(
      NavigationOptions.addMealRoute,
      arguments: AddMealScreenArguments(
        AddMealExtension.fromIntakeTypeEntity(meal),
        now,
      ),
    );
  }
}
