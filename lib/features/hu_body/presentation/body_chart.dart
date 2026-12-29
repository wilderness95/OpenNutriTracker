import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_labels.dart';

/// The course of one measurement. The days between readings count: two
/// measurements a month apart are drawn four times as far from each other as
/// two a week apart.
class BodyChart extends StatelessWidget {
  final List<BodyReading> readings;
  final double? goal;

  /// A line alone, for a row in a list.
  final bool small;

  const BodyChart({
    super.key,
    required this.readings,
    this.goal,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    final accent = Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;
    final first = readings.first.day;
    double x(DateTime day) => day.difference(first).inHours / 24;
    final spots = [
      for (final reading in readings) FlSpot(x(reading.day), reading.cm),
    ];
    final values = [
      for (final spot in spots) spot.y,
      if (!small && goal != null) goal!,
    ];
    var low = values.reduce((a, b) => a < b ? a : b);
    var high = values.reduce((a, b) => a > b ? a : b);
    // A centimetre up and down must not look like a mountain range.
    final room = ((high - low) * 0.15).clamp(small ? 0.3 : 1.0, 20.0);
    low -= room;
    high += room;
    return ExcludeSemantics(
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: spots.last.x == 0 ? 1 : spots.last.x,
          minY: low,
          maxY: high,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: small
              ? const LineTouchData(enabled: false)
              : LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => palette.surfaceMuted,
                    getTooltipItems: (touched) => [
                      for (final spot in touched)
                        LineTooltipItem(
                          '${formatCm(context, spot.y)}\n'
                          '${formatBodyDay(context, readings[spot.spotIndex].day)}',
                          text.labelMedium ?? const TextStyle(),
                        ),
                    ],
                  ),
                ),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              if (!small && goal != null)
                HorizontalLine(
                  y: goal!,
                  color: palette.textMuted,
                  strokeWidth: 1.2,
                  dashArray: const [6, 4],
                ),
            ],
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              color: accent,
              barWidth: small ? 2.5 : 3,
              isStrokeCapRound: true,
              dotData: FlDotData(show: !small),
              belowBarData: BarAreaData(
                show: !small,
                color: accent.withValues(alpha: 0.12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
