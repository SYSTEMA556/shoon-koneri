import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/body_geometry.dart';

void main() {
  group('anchorRevealTarget（色を付けた文を、見える所へ動かす行き先）', () {
    // 画面の高さ 600、動ける範囲 0〜1230。今は 900 まで読み進めている
    double? target(double top, {double pixels = 900}) => anchorRevealTarget(
      top: top,
      pixels: pixels,
      viewport: 600,
      min: 0,
      max: 1230,
    );

    test('見えている帯（画面の上から 85%）の中なら、動かさない', () {
      // 帯は 900〜1410（両端を含む）
      expect(target(900), isNull);
      expect(target(1100), isNull);
      expect(target(1410), isNull);
    });

    test('帯より下なら、画面の上から2割の所に来る位置', () {
      // 帯は 0〜510。行き先は 文の位置 - 120
      expect(target(510.5, pixels: 0), 390.5);
      expect(target(900, pixels: 0), 780);
    });

    test('画面より上でも、同じ所に来る位置', () {
      expect(target(899.5), 779.5);
      expect(target(400), 280);
    });

    test('行き先は、動ける範囲に収める', () {
      // 100 - 120 は、先頭より手前
      expect(target(100), 0);
      // 1420 - 120 は、終わりより先
      expect(target(1420), 1230);
    });
  });

  group('本文のまわりの余白', () {
    // 端末の操作の領域（左から順に: 左・上・右・下）
    const wide = EdgeInsets.fromLTRB(40, 0, 24, 48);
    const narrow = EdgeInsets.fromLTRB(10, 0, 8, 12);

    test('縦書きは、左右で端末の戻る操作の領域を避ける（狭ければ 16）。上下は 16', () {
      expect(
        verticalBodyPadding(wide),
        const EdgeInsets.fromLTRB(40, 16, 24, 16),
      );
      expect(verticalBodyPadding(narrow), const EdgeInsets.all(16));
      expect(verticalBodyPadding(EdgeInsets.zero), const EdgeInsets.all(16));
    });

    test('横書きは、下で端末のホーム操作の領域を避ける（狭ければ 16）。左右は 16、上は無し', () {
      expect(
        horizontalBodyPadding(wide),
        const EdgeInsets.fromLTRB(16, 0, 16, 48),
      );
      expect(
        horizontalBodyPadding(narrow),
        const EdgeInsets.fromLTRB(16, 0, 16, 16),
      );
    });
  });

  group('pagedBodyPadding（ページ送りの余白）', () {
    const padding = EdgeInsets.fromLTRB(40, 16, 24, 16);

    test('列の高さの上限を超えるぶんは、下の余白に回す', () {
      // 使える高さは 800 - 32 = 768、上限は 401。余りは 367
      expect(
        pagedBodyPadding(padding, viewHeight: 800, lineLimit: 401),
        const EdgeInsets.fromLTRB(40, 16, 24, 16 + 367),
      );
    });

    test('上限が無いか、使える高さに収まっていれば、そのまま', () {
      expect(
        pagedBodyPadding(padding, viewHeight: 800, lineLimit: null),
        padding,
      );
      expect(
        pagedBodyPadding(padding, viewHeight: 800, lineLimit: 768),
        padding,
      );
      expect(
        pagedBodyPadding(padding, viewHeight: 800, lineLimit: 2000),
        padding,
      );
    });
  });

  group('scrollFraction（動ける範囲の中での割合）', () {
    test('先頭が 0、終わりが 1', () {
      expect(scrollFraction(pixels: 0, max: 900), 0);
      expect(scrollFraction(pixels: 225, max: 900), 0.25);
      expect(scrollFraction(pixels: 900, max: 900), 1);
    });

    test('範囲の外（引っ張って行き過ぎたとき）は、0〜1 に収める', () {
      expect(scrollFraction(pixels: -30, max: 900), 0);
      expect(scrollFraction(pixels: 930, max: 900), 1);
    });

    test('動ける範囲が無ければ、割合も無い', () {
      expect(scrollFraction(pixels: 0, max: 0), isNull);
      expect(scrollFraction(pixels: 0, max: -1), isNull);
    });
  });
}
