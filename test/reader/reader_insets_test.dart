import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_insets.dart';

void main() {
  const portrait = Size(400, 800);

  // 端末のバーが出ているとき（状態バー 24・ナビゲーションバー 48）
  const barsShown = DeviceInsets(
    screen: portrait,
    padding: EdgeInsets.only(top: 24, bottom: 48),
    viewPadding: EdgeInsets.only(top: 24, bottom: 48),
    systemGestureInsets: EdgeInsets.only(left: 30, right: 30, bottom: 48),
  );
  // 端末のバーが隠れているとき
  const barsHidden = DeviceInsets(screen: portrait);

  group('ReaderInsets（読書画面が覚えておく端末の余白）', () {
    test('最初に届いた余白は、本文にも操作バーにもそのまま使う', () {
      final insets = ReaderInsets.first(barsShown);

      expect(insets.reading.padding, barsShown.padding);
      expect(insets.reading.systemGestureInsets, barsShown.systemGestureInsets);
      expect(insets.chrome, const EdgeInsets.only(top: 24, bottom: 48));
    });

    test('端末のバーが隠れて余白が減ったら、本文の余白は減らし、操作バーの余白は覚えておく', () {
      final insets = ReaderInsets.first(barsShown).observed(barsHidden);

      expect(insets.reading.padding, EdgeInsets.zero);
      expect(insets.reading.viewPadding, EdgeInsets.zero);
      expect(insets.reading.systemGestureInsets, EdgeInsets.zero);
      expect(insets.chrome, const EdgeInsets.only(top: 24, bottom: 48));
    });

    test('端末のバーがまた出て余白が増えても、本文の余白は増やさない', () {
      final insets = ReaderInsets.first(
        barsShown,
      ).observed(barsHidden).observed(barsShown);

      expect(insets.reading.padding, EdgeInsets.zero);
      expect(insets.reading.systemGestureInsets, EdgeInsets.zero);
      expect(insets.chrome, const EdgeInsets.only(top: 24, bottom: 48));
    });

    test('端末のバーが隠れていても届く余白（欠き込みなど）は、本文の余白に残す', () {
      const notchShown = DeviceInsets(
        screen: portrait,
        padding: EdgeInsets.only(top: 40, bottom: 48),
        viewPadding: EdgeInsets.only(top: 40, bottom: 48),
      );
      const notchHidden = DeviceInsets(
        screen: portrait,
        padding: EdgeInsets.only(top: 32),
        viewPadding: EdgeInsets.only(top: 32),
      );

      final insets = ReaderInsets.first(
        notchShown,
      ).observed(notchHidden).observed(notchShown);

      expect(insets.reading.padding, const EdgeInsets.only(top: 32));
      expect(insets.chrome, const EdgeInsets.only(top: 40, bottom: 48));
    });

    test('読み始めから端末のバーが隠れていても、あとで出てきたら操作バーの余白を覚える', () {
      final insets = ReaderInsets.first(barsHidden).observed(barsShown);

      expect(insets.reading.padding, EdgeInsets.zero);
      expect(insets.chrome, const EdgeInsets.only(top: 24, bottom: 48));
    });

    test('操作バーの下の余白は、ボタンの帯とジェスチャーの領域の大きいほう', () {
      final insets = ReaderInsets.first(
        const DeviceInsets(
          screen: portrait,
          padding: EdgeInsets.only(bottom: 24),
          viewPadding: EdgeInsets.only(bottom: 24),
          systemGestureInsets: EdgeInsets.only(left: 30, right: 30, bottom: 32),
        ),
      );

      // 左右のジェスチャーの領域（戻る操作）は、バーの置き場所には関わらない
      expect(insets.chrome, const EdgeInsets.only(bottom: 32));
    });

    test('画面の大きさが変わったら（向きを変えたら）、覚え直す', () {
      const landscape = DeviceInsets(
        screen: Size(800, 400),
        padding: EdgeInsets.only(left: 32, right: 48),
        viewPadding: EdgeInsets.only(left: 32, right: 48),
      );

      final insets = ReaderInsets.first(
        barsShown,
      ).observed(barsHidden).observed(landscape);

      expect(insets.reading.padding, landscape.padding);
      expect(insets.chrome, const EdgeInsets.only(left: 32, right: 48));
    });

    test('同じ余白が届いても、覚えている値は変わらない', () {
      final before = ReaderInsets.first(barsShown).observed(barsHidden);
      final after = before.observed(barsHidden);

      expect(after.reading.padding, before.reading.padding);
      expect(after.chrome, before.chrome);
    });
  });

  group('controlsOverlap（操作バーが本文の上の端から重なる高さ）', () {
    // 操作バーそのものの高さ（状態バーのぶんを除く）
    const toolbar = 56.0;

    test('端末のバーが隠れている間は、状態バーと操作バーを合わせた高さ', () {
      final insets = ReaderInsets.first(barsShown).observed(barsHidden);

      expect(insets.controlsOverlap(controlsHeight: toolbar), 24 + toolbar);
    });

    test('本文が上の余白を避けているぶんは、重なりに数えない', () {
      // 開いた直後。端末のバーがまだ出ていて、本文は状態バーを避けている
      final insets = ReaderInsets.first(barsShown);

      expect(insets.controlsOverlap(controlsHeight: toolbar), toolbar);
    });

    test('端末のバーが隠れて本文が上へ広がっても、本文の先頭の画面上の位置は変わらない', () {
      // 本文の上の端 ＋ 先頭に入れる余白
      double firstLineOf(ReaderInsets insets) =>
          insets.reading.padding.top +
          insets.controlsOverlap(controlsHeight: toolbar);

      final opened = ReaderInsets.first(barsShown);
      final reading = opened.observed(barsHidden);

      expect(firstLineOf(reading), firstLineOf(opened));
      expect(firstLineOf(reading), 24 + toolbar);
    });

    test('欠き込みは本文が自分で避けているので、その先のぶんだけを数える', () {
      final insets =
          ReaderInsets.first(
            const DeviceInsets(
              screen: portrait,
              padding: EdgeInsets.only(top: 40),
              viewPadding: EdgeInsets.only(top: 40),
            ),
          ).observed(
            const DeviceInsets(
              screen: portrait,
              padding: EdgeInsets.only(top: 32),
              viewPadding: EdgeInsets.only(top: 32),
            ),
          );

      expect(
        insets.controlsOverlap(controlsHeight: toolbar),
        40 + toolbar - 32,
      );
    });
  });

  group('bottomGuardHeight（触っても何も起きない領域の高さ）', () {
    test('画面の高さの割合で決まる', () {
      expect(bottomGuardHeight(screenHeight: 800, percent: 10), 80);
      expect(bottomGuardHeight(screenHeight: 800, percent: 0), 0);
    });

    test('割合は 0〜25% に収める', () {
      expect(bottomGuardHeight(screenHeight: 800, percent: 60), 200);
      expect(bottomGuardHeight(screenHeight: 800, percent: -5), 0);
    });
  });
}
