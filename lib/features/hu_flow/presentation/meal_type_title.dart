import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_activity/presentation/add_activity_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/hu_flow/presentation/haptics.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The add-food screen's title: the meal being logged, and a tap away the
/// other meals and what else can be added.
///
/// The + opens that screen for the meal the clock suggests, so changing it
/// has to be this close.
class MealTypeTitle extends StatelessWidget {
  final AddMealType mealType;
  final ValueChanged<AddMealType> onChanged;
  final DateTime day;
  final bool showActivityTracking;

  const MealTypeTitle({
    super.key,
    required this.mealType,
    required this.onChanged,
    required this.day,
    required this.showActivityTracking,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Semantics(
      identifier: 'add-meal-type-menu',
      container: true,
      child: PopupMenuButton<VoidCallback>(
        tooltip: '',
        position: PopupMenuPosition.under,
        onSelected: (choose) => choose(),
        itemBuilder: (_) => [
          for (final type in AddMealType.values)
            _item(
              context,
              identifier: 'add-meal-type-${type.getIntakeType().name}',
              icon: type.getIntakeType().getIconData(),
              label: type.getTypeName(context),
              selected: type == mealType,
              onChosen: () {
                Haptics.tick();
                onChanged(type);
              },
            ),
          const PopupMenuDivider(),
          if (showActivityTracking)
            _item(
              context,
              identifier: 'add-meal-type-activity',
              icon: Icons.directions_run_rounded,
              label: s.activityLabel,
              onChosen: () => Navigator.of(context).pushNamed(
                NavigationOptions.addActivityRoute,
                arguments: AddActivityScreenArguments(day: day),
              ),
            ),
          _item(
            context,
            identifier: 'add-meal-type-recipes',
            icon: Icons.menu_book_outlined,
            label: s.recipesLabel,
            onChosen: () =>
                Navigator.of(context).pushNamed(NavigationOptions.recipesRoute),
          ),
        ],
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                mealType.getTypeName(context),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.arrow_drop_down_rounded),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<VoidCallback> _item(
    BuildContext context, {
    required String identifier,
    required IconData icon,
    required String label,
    required VoidCallback onChosen,
    bool selected = false,
  }) {
    final accent = selected ? Theme.of(context).colorScheme.primary : null;
    return PopupMenuItem(
      value: onChosen,
      child: Semantics(
        identifier: identifier,
        selected: selected,
        child: Row(
          children: [
            Icon(icon, color: accent),
            const SizedBox(width: 12),
            Flexible(
              child: Text(label, style: TextStyle(color: accent)),
            ),
          ],
        ),
      ),
    );
  }
}
