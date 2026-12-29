import 'package:flutter/foundation.dart';

/// A day the Diary should turn to, asked for by another tab. The Diary sets it
/// back to null once it has.
final diaryDayRequest = ValueNotifier<DateTime?>(null);
