import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/features/hu_steps/domain/step_credit_calc.dart';

void main() {
  group('extraSteps', () {
    test('counts only what the activity level does not already include', () {
      int extra(UserPALEntity pal) =>
          StepCreditCalc.extraSteps(steps: 12000, workoutSteps: 0, pal: pal);

      expect(extra(UserPALEntity.sedentary), 7000);
      expect(extra(UserPALEntity.lowActive), 4500);
      expect(extra(UserPALEntity.active), 2000);
      expect(extra(UserPALEntity.veryActive), 0);
    });

    test('leaves out steps taken during workouts, and never goes negative', () {
      expect(
        StepCreditCalc.extraSteps(
          steps: 12000,
          workoutSteps: 6000,
          pal: UserPALEntity.sedentary,
        ),
        1000,
      );
      expect(
        StepCreditCalc.extraSteps(
          steps: 3000,
          workoutSteps: 6000,
          pal: UserPALEntity.sedentary,
        ),
        0,
      );
    });
  });

  test('10 000 extra steps are worth about 285 kcal at 80 kg and 172 cm', () {
    // 10 000 × 0.71208 m = 7.12 km; 0.5 kcal/kg/km × 80 kg × 7.12 km.
    expect(
      StepCreditCalc.kcal(extraSteps: 10000, weightKg: 80, heightCm: 172),
      closeTo(284.8, 0.1),
    );
    expect(StepCreditCalc.minutes(10000), 100);
  });
}
