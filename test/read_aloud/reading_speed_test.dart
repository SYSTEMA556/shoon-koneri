import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/read_aloud/reading_speed.dart';
import 'package:novelty/read_aloud/ui/speed_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FastReading.enabled.value = false;
  });
  tearDown(() => FastReading.enabled.value = false);

  test('0.05 刻みにそろえ、範囲に収める', () {
    expect(snapReadingSpeed(1.13), 1.15);
    expect(snapReadingSpeed(0.8), 0.8);
    expect(snapReadingSpeed(9), maxReadingSpeed);
    expect(snapReadingSpeed(9, max: maxUsualSpeed), maxUsualSpeed);
    expect(snapReadingSpeed(0), minReadingSpeed);
    // 刻みを足し続けても端数が出ない
    var speed = minReadingSpeed;
    for (var i = 0; i < 56; i++) {
      speed = roundReadingSpeed(speed + readingSpeedStep);
    }
    expect(speed, maxReadingSpeed);
  });

  test('表示は、小数1桁で足りれば1桁', () {
    expect(readingSpeedLabel(1), '1.0倍');
    expect(readingSpeedLabel(1.2), '1.2倍');
    expect(readingSpeedLabel(1.15), '1.15倍');
  });

  test('手で入れた数字を読む', () {
    expect(parseReadingSpeed('1.33'), 1.33);
    expect(parseReadingSpeed(' 1.5倍 '), 1.5);
    expect(parseReadingSpeed('１．２５'), 1.25);
    expect(parseReadingSpeed('1。2'), 1.2);
    expect(parseReadingSpeed('2'), 2.0);
    expect(parseReadingSpeed('9', max: maxUsualSpeed), maxUsualSpeed);
    expect(parseReadingSpeed('0'), minReadingSpeed);
    for (final bad in ['', 'はやく', '1.2.3', '-1', '.']) {
      expect(parseReadingSpeed(bad), isNull, reason: bad);
    }
  });

  group('速さの部品', () {
    late List<double> changed;
    Future<void> open(WidgetTester tester, double speed) async {
      changed = [];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpeedPicker(speed: speed, onChanged: changed.add),
          ),
        ),
      );
    }

    final field = find.byKey(const ValueKey('reading-speed'));
    String shown(WidgetTester tester) =>
        tester.widget<TextField>(field).controller!.text;

    testWidgets('ボタンは1刻みずつ、つまみは離したときに一度だけ知らせる', (tester) async {
      await open(tester, 1.5);
      await tester.tap(find.byTooltip('少し速く'));
      await tester.pump();
      expect(changed, [1.55]);
      await tester.tap(find.byTooltip('少し遅く'));
      await tester.pump();
      expect(changed, [1.55, 1.5]);

      changed.clear();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Slider)),
      );
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(600, 0));
      await tester.pump();
      expect(changed, isEmpty);
      expect(shown(tester), '2.0');
      await gesture.up();
      await tester.pump();
      expect(changed, [maxUsualSpeed]);
    });

    testWidgets('数字を打って決められる。読めない文字では変えない', (tester) async {
      await open(tester, 1);
      await tester.enterText(field, '1.33');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(changed, [1.33]);
      expect(shown(tester), '1.33');

      await tester.enterText(field, 'はやく');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(changed, [1.33]);
      expect(find.text('数字で入れてください'), findsOneWidget);

      // 上限を超えた数字は、上限に直す
      await tester.enterText(field, '5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(changed, [1.33, maxUsualSpeed]);
      expect(find.text('数字で入れてください'), findsNothing);
    });

    testWidgets('2倍より上は、入れた人にだけ出す。切ると2倍へ戻す', (tester) async {
      await open(tester, 2);
      final fast = find.widgetWithText(ChoiceChip, '3.0倍');
      expect(fast, findsNothing);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(fast);
      await tester.pumpAndSettle();
      expect(changed, [3.0]);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(fast, findsNothing);
      expect(changed, [3.0, 2.0]);
      expect(shown(tester), '2.0');
    });

    test('上限の設定を覚えておく', () async {
      await FastReading.select(value: true);
      FastReading.enabled.value = false;
      await FastReading.load();
      expect(FastReading.enabled.value, isTrue);
    });
  });
}
