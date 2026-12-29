import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/meal_type_suggester.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_activity/presentation/add_activity_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/intake_vertical_list.dart';
import 'package:opennutritracker/features/hu_home/presentation/day_section_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// One meal of the day as [HomeLoadedState] has it, in four sets of fields.
typedef MealOfDay = ({
  IntakeTypeEntity type,
  List<IntakeEntity> intakes,
  double kcalTarget,
  int sharePct,
});

extension MealsOfDay on HomeLoadedState {
  List<MealOfDay> get meals => [
    (
      type: IntakeTypeEntity.breakfast,
      intakes: breakfastIntakeList,
      kcalTarget: breakfastKcalTarget,
      sharePct: breakfastSharePct,
    ),
    (
      type: IntakeTypeEntity.lunch,
      intakes: lunchIntakeList,
      kcalTarget: lunchKcalTarget,
      sharePct: lunchSharePct,
    ),
    (
      type: IntakeTypeEntity.dinner,
      intakes: dinnerIntakeList,
      kcalTarget: dinnerKcalTarget,
      sharePct: dinnerSharePct,
    ),
    (
      type: IntakeTypeEntity.snack,
      intakes: snackIntakeList,
      kcalTarget: snackKcalTarget,
      sharePct: snackSharePct,
    ),
  ];

  /// Without the meals opted out of, unless something was logged there.
  List<MealOfDay> get shownMeals => [
    for (final meal in meals)
      if (IntakeVerticalList.isShown(
        sharePct: meal.sharePct,
        intakes: meal.intakes,
      ))
        meal,
  ];
}

/// The day's meals and activities, a line each: what was eaten, or how much
/// still fits in. The meal the clock suggests has its + filled in.
class MealsCard extends StatelessWidget {
  final HomeLoadedState state;

  const MealsCard({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    final suggested = MealTypeSuggester.suggestFromTime(
      DateTime.now(),
      mealSharesPct: {
        ConfigEntity.mealKeyBreakfast: state.breakfastSharePct,
        ConfigEntity.mealKeyLunch: state.lunchSharePct,
        ConfigEntity.mealKeyDinner: state.dinnerSharePct,
        ConfigEntity.mealKeySnack: state.snackSharePct,
      },
    );
    final rows = [
      for (final meal in state.shownMeals)
        _mealRow(context, meal, suggested: meal.type == suggested),
      if (state.showActivityTracking) _activityRow(context),
    ];
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing4),
      child: Column(
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index > 0)
              Divider(
                height: 1,
                indent: Dimens.spacing16,
                endIndent: Dimens.spacing16,
                color: palette.border,
              ),
            row,
          ],
        ],
      ),
    );
  }

  Widget _mealRow(
    BuildContext context,
    MealOfDay meal, {
    required bool suggested,
  }) {
    final s = S.of(context);
    final type = AddMealExtension.fromIntakeTypeEntity(meal.type);
    void add() => Navigator.of(context).pushNamed(
      NavigationOptions.addMealRoute,
      arguments: AddMealScreenArguments(type, DateTime.now()),
    );
    final String note;
    if (meal.intakes.isNotEmpty) {
      note = [for (final intake in meal.intakes) ?intake.meal.name].join(', ');
    } else {
      // Never more than the day itself has left.
      final room = math.min(meal.kcalTarget, state.totalKcalLeft);
      note = room < 10
          ? ''
          : s.homeMealRoomLeft(
              // To the ten: "about 633" would be a contradiction.
              EnergyDisplay.formatWithUnit(context, (room / 10).round() * 10),
            );
    }
    return _Row(
      identifier: 'home-meal-${meal.type.name}',
      icon: meal.type.getIconData(),
      title: type.getTypeName(context),
      note: note,
      kcals: [for (final intake in meal.intakes) intake.totalKcal],
      suggested: suggested,
      onAdd: add,
      onTap: meal.intakes.isEmpty
          ? add
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MealOfDayScreen(type: meal.type),
              ),
            ),
    );
  }

  Widget _activityRow(BuildContext context) {
    final s = S.of(context);
    final activities = state.userActivityList;
    void add() => Navigator.of(context).pushNamed(
      NavigationOptions.addActivityRoute,
      arguments: AddActivityScreenArguments(day: DateTime.now()),
    );
    return _Row(
      identifier: 'home-activities',
      icon: UserActivityEntity.getIconData(),
      title: s.activityLabel,
      note: activities.isEmpty
          ? s.activityExample
          : [
              for (final activity in activities)
                activity.physicalActivityEntity.getName(context),
            ].join(', '),
      kcals: [for (final activity in activities) activity.burnedKcal],
      suggested: false,
      onAdd: add,
      onTap: activities.isEmpty
          ? add
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ActivitiesOfDayScreen(),
              ),
            ),
    );
  }
}

class _Row extends StatelessWidget {
  final String identifier;
  final IconData icon;
  final String title;
  final String note;
  final List<double> kcals;
  final bool suggested;
  final VoidCallback onAdd;
  final VoidCallback onTap;

  const _Row({
    required this.identifier,
    required this.icon,
    required this.title,
    required this.note,
    required this.kcals,
    required this.suggested,
    required this.onAdd,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    return Semantics(
      identifier: identifier,
      container: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Dimens.spacing16,
            Dimens.spacing4,
            Dimens.spacing8,
            Dimens.spacing4,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.13),
                  borderRadius: Dimens.borderRadiusS,
                ),
                child: Icon(icon, size: 22, color: scheme.primary),
              ),
              const SizedBox(width: Dimens.spacing12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(height: 1.2),
                    ),
                    if (note.isNotEmpty)
                      Text(
                        note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall,
                      ),
                  ],
                ),
              ),
              if (kcals.isNotEmpty) ...[
                const SizedBox(width: Dimens.spacing8),
                Text(
                  EnergyDisplay.formatSumWithUnit(context, kcals),
                  style: text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              Semantics(
                identifier: '$identifier-add',
                child: IconButton(
                  tooltip: s.addToSectionLabel(title),
                  onPressed: onAdd,
                  // A small circle in a full-sized touch target.
                  icon: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: suggested ? scheme.primary : palette.surfaceMuted,
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      size: 22,
                      color: suggested ? scheme.onPrimary : palette.textStrong,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
