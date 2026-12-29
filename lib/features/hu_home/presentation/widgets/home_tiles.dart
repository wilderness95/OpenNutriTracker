import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/log_water_dialog.dart';
import 'package:opennutritracker/features/home/presentation/widgets/quick_weight_widget.dart';
import 'package:opennutritracker/features/hu_flow/presentation/daily_goal_buzz.dart';
import 'package:opennutritracker/features/hu_home/domain/home_extras.dart';
import 'package:opennutritracker/features/hu_home/presentation/widgets/energy_card.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_widgets.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_display_format.dart';
import 'package:opennutritracker/generated/l10n.dart';

const _water = Color(0xFF3B8FD6);
const _weight = Color(0xFF8A6BC4);

/// Steps, water and weight: each its number, its goal, and a tap to change it.
class HomeTiles extends StatelessWidget {
  final HomeLoadedState state;
  final HomeExtras extras;

  const HomeTiles({super.key, required this.state, required this.extras});

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Dimens.spacing8,
      children: [
        Expanded(child: _steps()),
        Expanded(child: _waterTile(context)),
        Expanded(child: _weightTile(context)),
      ],
    ),
  );

  Widget _steps() => StepsBuilder(
    builder: (context, steps) {
      final s = S.of(context);
      void open() =>
          Navigator.of(context).pushNamed(NavigationOptions.healthSyncRoute);
      final color = Theme.of(context).colorScheme.primary;
      if (!steps.enabled) {
        return _Tile(
          identifier: 'home-steps-chip',
          icon: Icons.directions_walk_rounded,
          color: color,
          value: s.stepsLabel,
          note: s.homeStepsOff,
          onTap: open,
        );
      }
      return DailyGoalBuzz(
        counts: [(now: steps.stepsToday, goal: steps.goal)],
        child: _Tile(
          identifier: 'home-steps-chip',
          icon: steps.stepsToday >= steps.goal
              ? Icons.check_circle_rounded
              : Icons.directions_walk_rounded,
          color: color,
          value: formatSteps(context, steps.stepsToday),
          note: s.homeGoalValue(formatSteps(context, steps.goal)),
          progress: steps.goal <= 0 ? 0 : steps.stepsToday / steps.goal,
          onTap: open,
        ),
      );
    },
  );

  Widget _waterTile(BuildContext context) {
    final imperial = state.usesImperialUnits;
    final number = NumberFormat('0.##', _locale(context));
    // Litres: "1 250 / 2 500 ml" has no room in a third of the screen.
    String amount(int ml) => imperial
        ? '${UnitCalc.mlToFlOz(ml.toDouble()).round()} ${S.of(context).flOzUnit}'
        : '${number.format(ml / 1000)} l';
    return _Tile(
      identifier: 'home-water-chip',
      icon: Icons.water_drop_rounded,
      color: _water,
      value: amount(state.waterMlToday),
      note: S.of(context).homeGoalValue(amount(state.waterGoalMl)),
      progress: state.waterGoalMl <= 0
          ? 0
          : state.waterMlToday / state.waterGoalMl,
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => LogWaterDialog(usesImperialUnits: imperial),
      ),
    );
  }

  Widget _weightTile(BuildContext context) {
    final s = S.of(context);
    final decimalPoint = NumberFormat.decimalPattern(
      _locale(context),
    ).symbols.DECIMAL_SEP;
    String amount(double kg) => formatBodyWeight(
      kg,
      state.bodyWeightUnit,
      kgLabel: s.kgLabel,
      lbLabel: s.lbsLabel,
      stLabel: s.stLabel,
    ).replaceAll('.', decimalPoint);
    final target = extras.targetWeightKg;
    return _Tile(
      identifier: 'home-weight-chip',
      icon: Icons.monitor_weight_rounded,
      color: _weight,
      value: amount(state.userWeightKg),
      note: target == null ? s.weightLabel : s.homeGoalValue(amount(target)),
      progress: extras.weightProgress(state.userWeightKg),
      onTap: () => QuickWeightWidget(
        weightKg: state.userWeightKg,
        bodyWeightUnit: state.bodyWeightUnit,
      ).showWeightDialog(context),
    );
  }

  static String _locale(BuildContext context) =>
      Localizations.localeOf(context).toLanguageTag();
}

class _Tile extends StatelessWidget {
  final String identifier;
  final IconData icon;
  final Color color;
  final String value;
  final String note;

  /// Null where there is no goal to run towards.
  final double? progress;
  final VoidCallback onTap;

  const _Tile({
    required this.identifier,
    required this.icon,
    required this.color,
    required this.value,
    required this.note,
    this.progress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    return Semantics(
      identifier: identifier,
      button: true,
      child: AppCard(
        borderRadius: Dimens.radiusM,
        padding: const EdgeInsets.all(Dimens.spacing12),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          // The bars line up, also where one of the texts had to shrink.
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  Icon(icon, size: 20, color: color),
                  const SizedBox(width: 5),
                  Text(
                    value,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                note,
                style: text.bodySmall?.copyWith(color: palette.textMuted),
              ),
            ),
            const SizedBox(height: Dimens.spacing8),
            if (progress case final progress?)
              ProgressLine(value: progress, color: color)
            else
              // As tall as the bar its neighbours have.
              const SizedBox(height: 5),
          ],
        ),
      ),
    );
  }
}
