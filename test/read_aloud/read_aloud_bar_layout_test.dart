import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_layout.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_motion.dart';

void main() {
  const compact = ReadAloudBarSizes.compact;
  const roomy = ReadAloudBarSizes.roomy;

  group('始めるボタンの大きさ', () {
    Size buttonSize({
      ReadAloudBarSizes sizes = compact,
      double textScale = 1,
      double maxWidth = 560,
      String text = readAloudStartText,
    }) => sizes.startButtonSize(
      textScaler: TextScaler.linear(textScale),
      maxWidth: maxWidth,
      text: text,
    );

    test('ふだんの文字の大きさでは、画面ごとの最低の幅になる', () {
      expect(buttonSize(), const Size(200, 56));
      expect(buttonSize(sizes: roomy), const Size(240, 64));
    });

    test('文字を大きくすると、幅が伸びる', () {
      // 余白4・円盤48・文字36×4・文字の左右の余白24・ゆとり16
      expect(buttonSize(textScale: 2).width, 236);
    });

    test('文言を長くすると、幅もついてくる', () {
      // 余白4・円盤48・文字18×8・文字の左右の余白24・ゆとり16
      expect(buttonSize(text: 'ここから読み上げ').width, 236);
    });

    test('使える幅より広くはならない', () {
      expect(buttonSize(textScale: 2, maxWidth: 180).width, 180);
    });
  });

  group('開くときの部品の位置', () {
    // 幅360の板の真ん中に、幅200のボタンがある
    const layout = ReadAloudOpeningLayout(
      sizes: compact,
      button: Size(200, 56),
      panel: Size(360, 83),
    );

    test('円盤は、ボタンの左の端から板の左の端へ移る', () {
      expect(layout.discInButton, const Offset(108, 41.5));
      expect(layout.discInPanel, const Offset(32, 57));
      expect(layout.discTravel, const Offset(76, -15.5));
    });

    test('文字は、円盤の右からボタンの右の端までを使う', () {
      expect(layout.labelLeft, 132);
      expect(layout.labelLeft + layout.labelWidth, 280);
    });
  });

  group('波紋の輪', () {
    const ring = ReadAloudRippleRing(delay: 0.16, opacity: 0.22);
    ReadAloudRippleLook? lookAt(double open) =>
        ring.lookAt(open, discSize: 48, panelWidth: 360);

    test('出る前と消えたあとは、描かない', () {
      expect(lookAt(0.1), isNull);
      expect(lookAt(1), isNull);
    });

    test('円盤のふちから広がり、太く薄くなる', () {
      final early = lookAt(0.2)!;
      final late = lookAt(0.8)!;
      expect(early.radius, greaterThan(24));
      expect(late.radius, greaterThan(early.radius));
      expect(late.strokeWidth, greaterThan(early.strokeWidth));
      expect(late.opacity, lessThan(early.opacity));
    });
  });
}
