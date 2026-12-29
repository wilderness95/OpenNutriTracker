import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:opennutritracker/features/hu_flow/presentation/haptics.dart';

/// One daily count and the goal it runs towards.
typedef DailyCount = ({num now, num goal});

/// Buzzes when one of [counts] reaches its goal while it is on screen.
///
/// Only a count that grew to its goal says something was reached: one that
/// starts there does not, nor one whose goal moved under it (a changed
/// setting, another profile).
class DailyGoalBuzz extends StatefulWidget {
  /// Always in the same order.
  final List<DailyCount> counts;
  final Widget child;

  const DailyGoalBuzz({super.key, required this.counts, required this.child});

  @override
  State<DailyGoalBuzz> createState() => _DailyGoalBuzzState();
}

class _DailyGoalBuzzState extends State<DailyGoalBuzz> {
  @override
  void didUpdateWidget(DailyGoalBuzz old) {
    super.didUpdateWidget(old);
    for (final (i, count) in widget.counts.indexed) {
      if (i >= old.counts.length) break;
      final before = old.counts[i];
      if (count.goal > 0 &&
          before.goal == count.goal &&
          before.now < count.goal &&
          count.now >= count.goal) {
        unawaited(Haptics.goal());
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
