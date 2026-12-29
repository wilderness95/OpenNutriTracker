import 'package:auto_size_text/auto_size_text.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/hu_flow/presentation/daily_goal_buzz.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_cubit.dart';
import 'package:opennutritracker/generated/l10n.dart';

String formatSteps(BuildContext context, int steps) =>
    NumberFormat.decimalPattern(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(steps);

/// Builds from the app-wide [StepsCubit], or shows nothing where it is not
/// registered: upstream's widget tests pump whole screens without it.
class StepsBuilder extends StatelessWidget {
  final Widget Function(BuildContext context, StepsState state) builder;

  const StepsBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    if (!locator.isRegistered<StepsCubit>()) return const SizedBox.shrink();
    return BlocBuilder<StepsCubit, StepsState>(
      bloc: locator<StepsCubit>(),
      builder: builder,
    );
  }
}

AppPalette _paletteOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? AppPalette.dark
    : AppPalette.light;

/// Home: today's steps against the goal, beside the weight and water chips.
class QuickStepsWidget extends StatelessWidget {
  const QuickStepsWidget({super.key});

  @override
  Widget build(BuildContext context) => StepsBuilder(
    builder: (context, state) {
      if (!state.enabled) return const SizedBox.shrink();
      final palette = _paletteOf(context);
      final reached = state.stepsToday >= state.goal;
      return DailyGoalBuzz(
        counts: [(now: state.stepsToday, goal: state.goal)],
        child: Semantics(
          identifier: 'home-steps-chip',
          child: Material(
            color: Colors.transparent,
            borderRadius: Dimens.borderRadiusM,
            child: InkWell(
              borderRadius: Dimens.borderRadiusM,
              onTap: () => Navigator.of(
                context,
              ).pushNamed(NavigationOptions.healthSyncRoute),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Dimens.spacing12,
                  vertical: Dimens.spacing8,
                ),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: Dimens.borderRadiusM,
                  border: Border.all(
                    color: palette.border,
                    width: Dimens.hairline,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      reached
                          ? Icons.check_circle_rounded
                          : Icons.directions_walk_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: Dimens.spacing8),
                    Flexible(
                      child: Text(
                        S
                            .of(context)
                            .stepsOfGoalLabel(
                              formatSteps(context, state.stepsToday),
                              formatSteps(context, state.goal),
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: palette.textStrong,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Diary: the selected day's steps. Nothing on a day without a record.
class StepsDayCard extends StatelessWidget {
  final DateTime day;

  const StepsDayCard({super.key, required this.day});

  @override
  Widget build(BuildContext context) => StepsBuilder(
    builder: (context, state) {
      final steps = state.stepsOn(day);
      if (steps == null) return const SizedBox.shrink();
      final palette = _paletteOf(context);
      final text = Theme.of(context).textTheme;
      final accent = Theme.of(context).colorScheme.primary;
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing16,
          Dimens.spacing8,
          Dimens.spacing16,
          0,
        ),
        child: AppCard(
          padding: const EdgeInsets.all(Dimens.spacing16),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.directions_walk_rounded, color: accent, size: 20),
                  const SizedBox(width: Dimens.spacing8),
                  Expanded(
                    child: AutoSizeText(
                      S.of(context).stepsLabel,
                      style: text.titleMedium,
                      maxLines: 1,
                      minFontSize: 12,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    S
                        .of(context)
                        .stepsOfGoalLabel(
                          formatSteps(context, steps),
                          formatSteps(context, state.goal),
                        ),
                    style: text.titleSmall?.copyWith(
                      color: palette.textStrong,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Dimens.spacing8),
              ClipRRect(
                borderRadius: Dimens.borderRadiusS,
                child: LinearProgressIndicator(
                  value: (steps / state.goal).clamp(0.0, 1.0),
                  minHeight: 6,
                  color: accent,
                  backgroundColor: accent.withValues(alpha: 0.16),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Trends: steps per day over the selected range. Hidden until there is
/// something to plot.
class StepsTrendCard extends StatelessWidget {
  final int rangeDays;

  const StepsTrendCard({super.key, required this.rangeDays});

  @override
  Widget build(BuildContext context) => StepsBuilder(
    builder: (context, state) {
      if (state.days.isEmpty) return const SizedBox.shrink();
      final palette = _paletteOf(context);
      final text = Theme.of(context).textTheme;
      final color = Theme.of(context).colorScheme.primary;
      final now = DateTime.now();
      final spots = <FlSpot>[];
      final recorded = <int>[];
      for (var i = 0; i < rangeDays; i++) {
        final steps = state.stepsOn(
          DateTime(now.year, now.month, now.day - (rangeDays - 1 - i)),
        );
        spots.add(FlSpot(i.toDouble(), (steps ?? 0).toDouble()));
        if (steps != null) recorded.add(steps);
      }
      // Over the days with a record: days before sync was switched on are
      // unknown, not idle.
      final average = recorded.isEmpty
          ? 0
          : (recorded.reduce((a, b) => a + b) / recorded.length).round();
      final goal = state.goal.toDouble();
      final highest = spots.fold<double>(goal, (m, s) => s.y > m ? s.y : m);

      return Padding(
        padding: const EdgeInsets.only(bottom: Dimens.spacing16),
        child: AppCard(
          padding: const EdgeInsets.all(Dimens.spacing20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AutoSizeText(
                      S.of(context).stepsLabel,
                      style: text.titleMedium,
                      maxLines: 1,
                      minFontSize: 12,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    S
                        .of(context)
                        .stepsAverageLabel(formatSteps(context, average)),
                    style: text.bodySmall?.copyWith(
                      color: palette.textMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Dimens.spacing20),
              Semantics(
                label: S.of(context).stepsLabel,
                child: SizedBox(
                  height: 140,
                  child: LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: (rangeDays - 1).toDouble(),
                      minY: 0,
                      maxY: highest * 1.15,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipItems: (touched) => [
                            for (final spot in touched)
                              LineTooltipItem(
                                formatSteps(context, spot.y.round()),
                                text.labelMedium ?? const TextStyle(),
                              ),
                          ],
                        ),
                      ),
                      extraLinesData: ExtraLinesData(
                        horizontalLines: [
                          HorizontalLine(
                            y: goal,
                            color: palette.textMuted,
                            strokeWidth: 1.2,
                            dashArray: const [6, 4],
                          ),
                        ],
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: true,
                          preventCurveOverShooting: true,
                          color: color,
                          barWidth: 3,
                          dotData: FlDotData(show: rangeDays <= 7),
                          belowBarData: BarAreaData(
                            show: true,
                            color: color.withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
