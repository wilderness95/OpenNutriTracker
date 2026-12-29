import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/kcal_goal_info_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';
import 'package:provider/provider.dart';

/// What is left of today's energy, and the three macros beside it.
///
/// Upstream's `DashboardWidget` says the same on a third more of the screen;
/// the rules for the ring's number, label and colour are its own.
class EnergyCard extends StatelessWidget {
  final HomeLoadedState state;

  const EnergyCard({super.key, required this.state});

  static const _ring = 148.0;

  void _explainGoal(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const KcalGoalInfoScreen()),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final dark = theme.brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    final inKj = context.watch<EnergyUnitProvider>().usesKilojoules;

    final goal = state.totalKcalDaily;
    final left = state.totalKcalLeft;
    final tooMuch = left < 0;
    final shown = tooMuch ? -left : (left > goal ? goal : left);
    final filled = tooMuch
        ? 1.0
        : goal <= 0
        ? 0.0
        : ((goal - left) / goal).clamp(0.0, 1.0);
    final label = switch ((inKj, tooMuch)) {
      (true, true) => '${s.kjLabel} ${s.energyTooMuchLabel}',
      (true, false) => '${s.kjLabel} ${s.energyLeftLabel}',
      (false, true) => s.kcalTooMuchLabel,
      (false, false) => s.kcalLeftLabel,
    };
    final value = EnergyDisplay.displayValue(context, shown);

    final ring = Semantics(
      identifier: 'home-kcal-gauge',
      label: '$value $label',
      hint: s.settingsKcalGoalInfoLabel,
      button: true,
      excludeSemantics: true,
      onTap: () => _explainGoal(context),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _explainGoal(context),
        child: CircularPercentIndicator(
          radius: _ring / 2,
          lineWidth: 14,
          percent: filled,
          animation: true,
          // At once on first sight, as upstream has it.
          animateToInitialPercent: false,
          animateFromLastPercent: true,
          animationDuration: 800,
          curve: AppMotion.emphasized,
          circularStrokeCap: CircularStrokeCap.round,
          backgroundColor: palette.surfaceMuted,
          progressColor: tooMuch
              ? theme.colorScheme.error
              : theme.colorScheme.primary,
          center: SizedBox(
            width: _ring - 40,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedFlipCounter(
                    duration: const Duration(milliseconds: 800),
                    curve: AppMotion.emphasized,
                    value: value,
                    textStyle: text.displaySmall?.copyWith(
                      height: 1,
                      letterSpacing: -1,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: text.bodySmall),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Widget sum(double kcal, String label) => Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            text: EnergyDisplay.formatValue(context, kcal),
            style: text.labelMedium,
            children: [TextSpan(text: ' $label', style: text.bodySmall)],
          ),
          maxLines: 1,
        ),
      ),
    );

    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing16),
      child: Row(
        children: [
          SizedBox(
            width: _ring,
            child: Column(
              children: [
                ring,
                const SizedBox(height: Dimens.spacing12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    sum(state.totalKcalSupplied, s.suppliedLabel),
                    const SizedBox(width: Dimens.spacing8),
                    sum(state.totalKcalBurned, s.burnedLabel),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: Dimens.spacing20),
          Expanded(
            child: Column(
              children: [
                _Macro(
                  label: s.mealCarbsLabel,
                  intake: state.totalCarbsIntake,
                  goal: state.totalCarbsGoal,
                  color: palette.carbs,
                ),
                const SizedBox(height: Dimens.spacing16),
                _Macro(
                  label: s.mealProteinLabel,
                  intake: state.totalProteinsIntake,
                  goal: state.totalProteinsGoal,
                  color: palette.protein,
                ),
                const SizedBox(height: Dimens.spacing16),
                _Macro(
                  label: s.mealFatLabel,
                  intake: state.totalFatsIntake,
                  goal: state.totalFatsGoal,
                  color: palette.fat,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Macro extends StatelessWidget {
  final String label;
  final double intake;
  final double goal;
  final Color color;

  const _Macro({
    required this.label,
    required this.intake,
    required this.goal,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: '${intake.toInt()}',
                style: text.titleMedium,
                children: [
                  TextSpan(
                    text: ' / ${goal.toInt()} g',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          ProgressLine(
            value: goal <= 0 ? 0 : intake / goal,
            color: color,
            height: 8,
          ),
        ],
      ),
    );
  }
}

/// A rounded bar that moves to a new value, but starts at its first one.
class ProgressLine extends StatelessWidget {
  final double value;
  final Color color;
  final double height;

  const ProgressLine({
    super.key,
    required this.value,
    required this.color,
    this.height = 5,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 800),
        curve: AppMotion.emphasized,
        builder: (context, value, _) => LinearProgressIndicator(
          value: value,
          minHeight: height,
          borderRadius: BorderRadius.circular(height),
          backgroundColor: palette.surfaceMuted,
          valueColor: AlwaysStoppedAnimation(color),
        ),
      ),
    );
  }
}
