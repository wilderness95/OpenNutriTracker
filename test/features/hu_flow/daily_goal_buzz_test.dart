import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/hu_flow/presentation/daily_goal_buzz.dart';

void main() {
  testWidgets('buzzes when a count grows to its goal, and only then', (
    tester,
  ) async {
    var beats = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') beats++;
        return null;
      },
    );

    Future<int> show(num kcal, num water, {num goal = 2000}) async {
      beats = 0;
      await tester.pumpWidget(
        DailyGoalBuzz(
          counts: [(now: kcal, goal: goal), (now: water, goal: 2500)],
          child: const SizedBox(),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      return beats;
    }

    expect(await show(2100, 0), 0, reason: 'opened past the goal');
    expect(await show(1500, 0), 0, reason: 'an entry was deleted');
    expect(await show(1900, 0), 0);
    expect(await show(2000, 0), 2, reason: 'reached');
    expect(await show(2300, 0), 0, reason: 'was past it already');
    expect(await show(1000, 2500), 2, reason: 'water counts too');
    expect(await show(1000, 2500, goal: 900), 0, reason: 'only the goal moved');
    expect(await show(0, 0, goal: 0), 0, reason: 'nothing loaded');
    expect(await show(10, 0, goal: 0), 0);
  });
}
