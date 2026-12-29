import 'dart:async';

import 'package:flutter/services.dart';

/// The app's touch feedback, one word per meaning so that the same thing
/// always feels the same. Android drops it where the user turned touch
/// feedback off.
abstract final class Haptics {
  /// Something small took effect: a food on the list, a swipe far enough.
  static void tick() => unawaited(HapticFeedback.selectionClick());

  /// Something is done: a food logged, a barcode read.
  static void done() => unawaited(HapticFeedback.mediumImpact());

  /// A daily goal is reached: two beats, unlike anything else here.
  static Future<void> goal() async {
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 140));
    await HapticFeedback.heavyImpact();
  }
}
