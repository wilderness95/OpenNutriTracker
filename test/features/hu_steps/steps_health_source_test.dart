import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';

/// The Dart half of the channel to `HealthConnectStepsReader.kt`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(HealthConnectStepsSource.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late HealthConnectStepsSource source;
  late MethodCall call;
  Object? answer;

  setUp(() {
    source = HealthConnectStepsSource();
    messenger.setMockMethodCallHandler(channel, (received) async {
      call = received;
      return answer;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('daily steps carry the window and the chosen app across', () async {
    answer = {'2026-05-23': 9000};
    final days = await source.readDailySteps(
      DateTime(2026, 5, 1),
      DateTime(2026, 5, 24),
      source: 'com.example.watch',
    );
    expect(days, {DateTime(2026, 5, 23): 9000});
    expect(call.arguments, {
      'from': '2026-05-01',
      'toExclusive': '2026-05-24',
      'source': 'com.example.watch',
    });
  });

  test('sources are decoded, with or without a name', () async {
    answer = [
      {'packageName': 'com.example.watch', 'label': 'Watch', 'stepsToday': 9},
      {'packageName': 'android', 'label': null, 'stepsToday': 0},
    ];
    final sources = await source.readSources(DateTime(2026, 5, 23));
    expect(call.arguments, {'today': '2026-05-23'});
    expect(sources.map((s) => (s.packageName, s.label, s.stepsToday)), [
      ('com.example.watch', 'Watch', 9),
      ('android', null, 0),
    ]);
  });

  test('the phone is recognised under its old and its new name', () {
    expect(StepSource.isPhone('android'), isTrue);
    expect(
      StepSource.isPhone('com.android.healthconnect.phone.jd5bdd37e1a8'),
      isTrue,
    );
    expect(StepSource.isPhone('com.heytap.health.international'), isFalse);
  });
}
