import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/hu_home/domain/home_extras.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';

/// "Today", its date, and the streak.
class TodayTitle extends StatelessWidget {
  final DateTime today;
  final int streak;

  const TodayTitle({super.key, required this.today, required this.streak});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Dimens.spacing20,
        Dimens.spacing12,
        Dimens.spacing16,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.homeTodayTitle,
                  style: text.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                Text(
                  DateFormat.MMMMEEEEd(
                    Localizations.localeOf(context).toLanguageTag(),
                  ).format(today),
                  style: text.bodyMedium?.copyWith(color: palette.textMuted),
                ),
              ],
            ),
          ),
          // One day is no row of days yet.
          if (streak > 1)
            Tooltip(
              message: s.homeStreakTooltip,
              triggerMode: TooltipTriggerMode.tap,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 7, 13, 7),
                decoration: ShapeDecoration(
                  color: palette.surface,
                  shape: const StadiumBorder(),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      size: 19,
                      color: Color(0xFFF08A24),
                    ),
                    const SizedBox(width: 5),
                    Text(s.homeStreakDays(streak), style: text.titleSmall),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The last seven days as rings that fill with what was eaten. Tapping one
/// opens that day.
class WeekStrip extends StatelessWidget {
  final DateTime today;
  final Map<DateTime, ({double eaten, double goal})> days;

  /// Today's figures, which Home knows sooner than the stored day.
  final ({double eaten, double goal}) todayFigures;
  final ValueChanged<DateTime> onDayTapped;

  const WeekStrip({
    super.key,
    required this.today,
    required this.days,
    required this.todayFigures,
    required this.onDayTapped,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Dimens.spacing12),
    child: Row(
      children: [
        for (var back = 6; back >= 0; back--)
          Expanded(child: _day(context, back)),
      ],
    ),
  );

  Widget _day(BuildContext context, int back) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    final accent = theme.colorScheme.primary;
    final day = DateTime(today.year, today.month, today.day - back);
    final isToday = back == 0;
    final figures = isToday ? todayFigures : days[day];
    final (:eaten, :goal) = figures ?? (eaten: 0.0, goal: 0.0);
    final share = goal <= 0 ? 0.0 : eaten / goal;
    final tooMuch =
        eaten > goal && goal > 0 && !isDayOnTarget(eaten: eaten, goal: goal);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Semantics(
      identifier: 'home-week-day-$back',
      button: true,
      excludeSemantics: true,
      label: S
          .of(context)
          .homeWeekDayLabel(
            DateFormat.MMMMEEEEd(locale).format(day),
            (share * 100).round(),
          ),
      onTap: () => onDayTapped(day),
      child: InkWell(
        borderRadius: Dimens.borderRadiusS,
        onTap: () => onDayTapped(day),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            color: isToday ? accent.withValues(alpha: 0.14) : null,
            borderRadius: Dimens.borderRadiusS,
          ),
          child: Column(
            children: [
              Text(
                DateFormat.E(locale).format(day),
                maxLines: 1,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isToday ? palette.textStrong : palette.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              CircularPercentIndicator(
                radius: 18,
                lineWidth: 3.5,
                percent: share.clamp(0.0, 1.0),
                circularStrokeCap: CircularStrokeCap.round,
                backgroundColor: palette.surfaceMuted,
                progressColor: tooMuch ? theme.colorScheme.error : accent,
                center: FittedBox(
                  child: Text('${day.day}', style: theme.textTheme.labelMedium),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
