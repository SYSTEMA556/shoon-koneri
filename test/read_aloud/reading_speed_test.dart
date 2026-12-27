import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/read_aloud/reading_speed.dart';
import 'package:novelty/read_aloud/ui/speed_picker.dart';

void main() {
  test('0.05 刻みにそろえ、範囲に収める', () {
    expect(snapReadingSpeed(1.13), 1.15);
    expect(snapReadingSpeed(0.8), 0.8);
    expect(snapReadingSpeed(9), maxReadingSpeed);
    expect(snapReadingSpeed(0), minReadingSpeed);
    // 刻みを足し続けても端数が出ない
    var speed = minReadingSpeed;
    for (var i = 0; i < readingSpeedDivisions; i++) {
      speed = snapReadingSpeed(speed + readingSpeedStep);
    }
    expect(speed, maxReadingSpeed);
  });

  test('表示は、小数1桁で足りれば1桁', () {
    expect(readingSpeedLabel(1), '1.0倍');
    expect(readingSpeedLabel(1.2), '1.2倍');
    expect(readingSpeedLabel(1.15), '1.15倍');
  });

  testWidgets('ボタンは1刻みずつ、つまみは離したときに一度だけ知らせる', (tester) async {
    final changed = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SpeedPicker(speed: 2, onChanged: changed.add)),
      ),
    );
    await tester.tap(find.byTooltip('少し速く'));
    await tester.pump();
    expect(changed, [2.05]);
    await tester.tap(find.byTooltip('少し遅く'));
    await tester.pump();
    expect(changed, [2.05, 2.0]);

    await tester.tap(find.widgetWithText(ChoiceChip, '2.5倍'));
    await tester.pump();
    expect(changed.last, 2.5);

    changed.clear();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Slider)),
    );
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(400, 0));
    await tester.pump();
    expect(changed, isEmpty);
    await gesture.up();
    await tester.pump();
    expect(changed, [maxReadingSpeed]);
  });
}
