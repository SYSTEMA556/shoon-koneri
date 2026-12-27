import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_appearance.dart';
import 'package:novelty/reader/reader_touch.dart';

void main() {
  const size = Size(400, 800);
  const rules = ReaderTouchRules(tapSlop: 8);
  const zones = TapZoneConfig(layout: TapZoneLayout.sides, sizePercent: 30);
  const center = Offset(200, 400);
  const leftEdge = Offset(10, 400);
  const rightEdge = Offset(390, 400);

  // 動かさずに離したタッチ
  TouchTrace tap(Offset at, {int heldMs = 80, bool moving = false}) =>
      TouchTrace(
        down: at,
        up: at,
        travel: 0,
        held: Duration(milliseconds: heldMs),
        contentWasMoving: moving,
      );

  // [from] から [by] だけ動かして離したタッチ
  TouchTrace swipe(Offset from, Offset by, {int heldMs = 120}) => TouchTrace(
    down: from,
    up: from + by,
    travel: by.distance,
    held: Duration(milliseconds: heldMs),
  );

  ReaderIntent resolve(
    TouchTrace trace, {
    TapZoneConfig? zones,
    bool isVertical = true,
    bool canPin = true,
  }) => resolveReaderTouch(
    trace,
    size: size,
    zones: zones,
    isVertical: isVertical,
    canPin: canPin,
    rules: rules,
  );

  group('タップ', () {
    test('ページボタンが無効なら、どこを押してもメニュー', () {
      expect(resolve(tap(center)), ReaderIntent.menu);
      expect(resolve(tap(leftEdge)), ReaderIntent.menu);
      expect(resolve(tap(rightEdge)), ReaderIntent.menu);
    });

    test('ページボタンが有効なら、縦書きは左が次へ・右が前へ・中央がメニュー', () {
      expect(resolve(tap(leftEdge), zones: zones), ReaderIntent.next);
      expect(resolve(tap(rightEdge), zones: zones), ReaderIntent.previous);
      expect(resolve(tap(center), zones: zones), ReaderIntent.menu);
    });

    test('ページボタンが有効なら、横書きは右が次へ', () {
      expect(
        resolve(tap(rightEdge), zones: zones, isVertical: false),
        ReaderIntent.next,
      );
    });

    test('しきい値ちょうどまでの動きはタップ', () {
      expect(
        resolve(swipe(leftEdge, const Offset(8, 0)), zones: zones),
        ReaderIntent.next,
      );
    });

    test('場所は、離した所ではなく触れた所で決まる', () {
      const trace = TouchTrace(
        down: Offset(118, 400),
        up: Offset(124, 400),
        travel: 6,
        held: Duration(milliseconds: 80),
      );
      // 120 が左の帯の境目。触れたのは帯の内側
      expect(resolve(trace, zones: zones), ReaderIntent.next);
    });
  });

  group('長押し', () {
    test('動かさずに 0.5 秒以上押して離すと、しおり', () {
      expect(resolve(tap(center, heldMs: 500)), ReaderIntent.pin);
      expect(resolve(tap(center, heldMs: 1500)), ReaderIntent.pin);
    });

    test('0.5 秒に届かなければタップ', () {
      expect(resolve(tap(center, heldMs: 499)), ReaderIntent.menu);
    });

    test('ページボタンの上でも、長押しはしおり', () {
      expect(
        resolve(tap(leftEdge, heldMs: 600), zones: zones),
        ReaderIntent.pin,
      );
    });

    test('長く押していても、動かしたらしおりにしない', () {
      expect(
        resolve(swipe(center, const Offset(40, 0), heldMs: 900)),
        ReaderIntent.next,
      );
      expect(
        resolve(swipe(center, const Offset(0, 40), heldMs: 900)),
        ReaderIntent.none,
      );
    });

    test('しおりを使えない画面では、長く押してもタップ', () {
      expect(
        resolve(tap(center, heldMs: 900), canPin: false),
        ReaderIntent.menu,
      );
      expect(
        resolve(tap(leftEdge, heldMs: 900), zones: zones, canPin: false),
        ReaderIntent.next,
      );
    });

    test('動かしてから元の場所に戻しても、しおりにしない', () {
      const trace = TouchTrace(
        down: center,
        up: center,
        travel: 30,
        held: Duration(milliseconds: 900),
      );
      expect(resolve(trace), ReaderIntent.none);
    });
  });

  group('どの部品も受け取らなかった動き', () {
    test('縦書きは、指を右へ動かすと次へ・左へ動かすと前へ', () {
      expect(resolve(swipe(center, const Offset(30, 0))), ReaderIntent.next);
      expect(
        resolve(swipe(center, const Offset(-30, 0))),
        ReaderIntent.previous,
      );
    });

    test('横書きは、指を上へ動かすと次へ・下へ動かすと前へ', () {
      expect(
        resolve(swipe(center, const Offset(0, -30)), isVertical: false),
        ReaderIntent.next,
      );
      expect(
        resolve(swipe(center, const Offset(0, 30)), isVertical: false),
        ReaderIntent.previous,
      );
    });

    test('話を切り替える軸の動きは、何もしない', () {
      expect(resolve(swipe(center, const Offset(0, -30))), ReaderIntent.none);
      expect(
        resolve(swipe(center, const Offset(30, 0)), isVertical: false),
        ReaderIntent.none,
      );
    });

    test('斜めの動きは、大きいほうの軸で決める', () {
      expect(resolve(swipe(center, const Offset(30, 12))), ReaderIntent.next);
      expect(resolve(swipe(center, const Offset(12, 30))), ReaderIntent.none);
    });

    test('向きは、触れた場所ではなく動いた向きで決まる', () {
      // 左の帯（押せば次へ）から左へ動かしたら、前へ
      expect(
        resolve(swipe(leftEdge, const Offset(-9, 0)), zones: zones),
        ReaderIntent.previous,
      );
      // ページボタンが無効でも働く
      expect(resolve(swipe(leftEdge, const Offset(9, 0))), ReaderIntent.next);
    });

    test('行って戻って、進む軸の動きがしきい値以下なら何もしない', () {
      const trace = TouchTrace(
        down: center,
        up: Offset(205, 400),
        travel: 40,
        held: Duration(milliseconds: 200),
      );
      expect(resolve(trace), ReaderIntent.none);
    });
  });

  group('動いている本文を止めるタッチ', () {
    test('タップでも何もしない', () {
      expect(resolve(tap(center, moving: true)), ReaderIntent.none);
      expect(
        resolve(tap(leftEdge, moving: true), zones: zones),
        ReaderIntent.none,
      );
    });

    test('長く押しても、しおりにしない', () {
      expect(
        resolve(tap(center, heldMs: 800, moving: true)),
        ReaderIntent.none,
      );
    });
  });

  group('ReaderTouchRules', () {
    test('長押しの合図は、動かさずに時間が経ったときだけ', () {
      const half = Duration(milliseconds: 500);
      expect(rules.isLongPress(travel: 0, held: half), isTrue);
      expect(rules.isLongPress(travel: 8, held: half), isTrue);
      expect(rules.isLongPress(travel: 9, held: half), isFalse);
      expect(
        rules.isLongPress(travel: 0, held: const Duration(milliseconds: 499)),
        isFalse,
      );
    });

    test('既定のしきい値は 18、長押しは 0.5 秒', () {
      const defaults = ReaderTouchRules();
      expect(defaults.tapSlop, 18);
      expect(defaults.longPress, const Duration(milliseconds: 500));
    });

    test('ダブルタップの既定は、0.3 秒以内・100 以内', () {
      const defaults = ReaderTouchRules();
      expect(defaults.doubleTapWindow, const Duration(milliseconds: 300));
      expect(defaults.doubleTapSlop, 100);
    });

    test('タップは、動かさずに短くたたいたものだけ', () {
      expect(rules.isTap(tap(center), canPin: true), isTrue);
      // しきい値までの動きは、動かしていない扱い
      expect(
        rules.isTap(swipe(center, const Offset(8, 0)), canPin: true),
        isTrue,
      );
      expect(
        rules.isTap(swipe(center, const Offset(9, 0)), canPin: true),
        isFalse,
      );
      // しおりになる長押しは、タップではない
      expect(rules.isTap(tap(center, heldMs: 500), canPin: true), isFalse);
      // 流れている本文を止めるためのタッチは、タップではない
      expect(rules.isTap(tap(center, moving: true), canPin: true), isFalse);
    });

    test('しおりを使えない画面では、長く押してもタップ', () {
      expect(rules.isTap(tap(center, heldMs: 500), canPin: false), isTrue);
    });

    test('タップと決めたものは、必ず触れた場所の操作になる', () {
      // isTap と resolveReaderTouch が、同じ境目で分かれることを確かめる
      final traces = [
        tap(center),
        tap(center, heldMs: 499),
        tap(center, heldMs: 500),
        tap(center, moving: true),
        swipe(center, const Offset(8, 0)),
        swipe(center, const Offset(9, 0)),
        swipe(center, const Offset(80, 0)),
      ];
      for (final canPin in [true, false]) {
        for (final trace in traces) {
          final intent = resolve(trace, canPin: canPin);
          expect(
            rules.isTap(trace, canPin: canPin),
            // ページボタンを使わないので、タップは必ずメニューになる
            intent == ReaderIntent.menu,
            reason: '$trace / canPin: $canPin → $intent',
          );
        }
      }
    });
  });

  group('reduceReaderChrome（操作バーの表示）', () {
    const hidden = ReaderChrome();
    const shown = ReaderChrome(controlsVisible: true);

    test('メニューの操作で、出す・隠すが入れ替わる', () {
      expect(reduceReaderChrome(hidden, ReaderIntent.menu), shown);
      expect(reduceReaderChrome(shown, ReaderIntent.menu), hidden);
    });

    test('ほかの操作では変わらない', () {
      for (final intent in [
        ReaderIntent.none,
        ReaderIntent.next,
        ReaderIntent.previous,
        ReaderIntent.pin,
      ]) {
        expect(reduceReaderChrome(hidden, intent), same(hidden));
        expect(reduceReaderChrome(shown, intent), same(shown));
      }
    });
  });
}
