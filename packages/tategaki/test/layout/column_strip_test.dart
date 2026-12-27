import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tategaki/src/layout/column.dart';
import 'package:tategaki/src/layout/column_strip.dart';
import 'package:tategaki/src/layout/tategaki_layout.dart';
import 'package:tategaki/tategaki.dart';

/// 横に並んだ列の帯の中の、場所の計算を確かめる。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ColumnStrip.startOf（列の始まり）', () {
    const widths = [20.0, 30.0, 20.0];

    test('手前の列の幅を足したもの', () {
      expect(ColumnStrip.startOf(0, widths), 0);
      expect(ColumnStrip.startOf(1, widths), 20);
      expect(ColumnStrip.startOf(2, widths), 50);
      expect(ColumnStrip.startOf(3, widths), 70);
    });

    test('列の幅は、要るぶんだけ読む（先の列まで計算させない）', () {
      var read = 0;
      final lazy = Iterable<double>.generate(1000, (_) {
        read++;
        return 20;
      });

      expect(ColumnStrip.startOf(3, lazy), 60);
      expect(read, 3);
    });
  });

  group('ColumnStrip.indexAt（読み始めの端からの距離にある列）', () {
    const widths = [20.0, 30.0, 20.0];

    test('距離を含む列の番号を返す', () {
      expect(ColumnStrip.indexAt(0, widths), 0);
      expect(ColumnStrip.indexAt(19.9, widths), 0);
      expect(ColumnStrip.indexAt(20, widths), 1);
      expect(ColumnStrip.indexAt(49.9, widths), 1);
      expect(ColumnStrip.indexAt(50, widths), 2);
      expect(ColumnStrip.indexAt(69.9, widths), 2);
    });

    test('読み始めの端より手前と、最後の列より先は、列が無い', () {
      expect(ColumnStrip.indexAt(-0.1, widths), isNull);
      expect(ColumnStrip.indexAt(70, widths), isNull);
      expect(ColumnStrip.indexAt(5, const []), isNull);
    });

    test('列の幅は、要るぶんだけ読む（先の列まで計算させない）', () {
      var read = 0;
      final lazy = Iterable<double>.generate(1000, (_) {
        read++;
        return 20;
      });

      expect(ColumnStrip.indexAt(45, lazy), 2);
      expect(read, 3);
    });
  });

  group('ColumnStrip.distanceFromReadingStart（読み始めの端からの距離）', () {
    test('右から並べる向きでは、右の端から測る', () {
      double fromRight(double dx) => ColumnStrip.distanceFromReadingStart(
        dx: dx,
        extent: 300,
        direction: AxisDirection.left,
      );

      expect(fromRight(300), 0);
      expect(fromRight(290), 10);
      expect(fromRight(0), 300);
    });

    test('左から並べる向きでは、左の端から測る', () {
      expect(
        ColumnStrip.distanceFromReadingStart(
          dx: 10,
          extent: 300,
          direction: AxisDirection.right,
        ),
        10,
      );
    });
  });

  group('ColumnStrip.firstVisibleElement（今見えている、最初の要素）', () {
    // 1文字ぶんの計測結果を借りて、好きな幅・要素の番号の列を作る
    final item = TategakiLayout.calculate(
      elements: TategakiParser.parse('あ'),
      maxHeight: 80,
      textStyle: const TextStyle(fontSize: 16),
    ).columns.first.placedItems.first.item;

    TategakiColumn column(double width, int firstElement) => TategakiColumn(
      placedItems: [
        TategakiPlacedItem(
          item: item,
          inlineOffset: 0,
          blockOffset: 0,
          elementIndex: firstElement,
        ),
      ],
      width: width,
      baseWidth: width,
    );

    // 幅だけを持つ、中身の無い列（空行）
    TategakiColumn blank(double width) =>
        TategakiColumn(placedItems: const [], width: width, baseWidth: width);

    test('読み進めた位置より先まで続く、最初の列の、最初の要素', () {
      // 列は 0〜20・20〜50・50〜70
      final columns = [column(20, 0), column(30, 12), column(20, 24)];

      expect(ColumnStrip.firstVisibleElement(0, columns), 0);
      expect(ColumnStrip.firstVisibleElement(19.9, columns), 0);
      // ちょうど列の終わりまで読み進めたら、次の列
      expect(ColumnStrip.firstVisibleElement(20, columns), 12);
      expect(ColumnStrip.firstVisibleElement(49.9, columns), 12);
      expect(ColumnStrip.firstVisibleElement(50, columns), 24);
    });

    test('中身の無い列（空行）は飛ばして、次の中身のある列を見る', () {
      // 列は 0〜20・幅 0 の空行・20〜40 の空行・40〜60
      final columns = [column(20, 0), blank(0), blank(20), column(20, 24)];

      expect(ColumnStrip.firstVisibleElement(20, columns), 24);
      expect(ColumnStrip.firstVisibleElement(30, columns), 24);
    });

    test('先に中身のある列が無ければ null', () {
      expect(
        ColumnStrip.firstVisibleElement(20, [column(20, 0), blank(20)]),
        isNull,
      );
      expect(ColumnStrip.firstVisibleElement(0, const []), isNull);
    });
  });

  group('ColumnStrip.revealTarget（列を、見える所へ動かす行き先）', () {
    // 画面の幅 300。今は 160 まで読み進めていて、見えているのは 160〜460
    double? target(double start, {bool jump = false}) =>
        ColumnStrip.revealTarget(
          start: start,
          width: 16,
          pixels: 160,
          viewport: 300,
          jump: jump,
        );

    test('列がまるごと見えていれば、動かさない', () {
      expect(target(160), isNull);
      expect(target(300), isNull);
      // 列の終わりが、見えている範囲の終わりにちょうど重なる
      expect(target(444), isNull);
    });

    test('はみ出していれば、列を画面の手前寄り（幅の1割）に置く', () {
      // 終わりが少しはみ出す
      expect(target(445), 415);
      expect(target(800), 770);
      // 手前に戻る向きでも同じ
      expect(target(159), 129);
    });

    test('行き先は、読み始めの端より手前にしない', () {
      expect(target(20), 0);
      expect(target(0), 0);
    });

    test('移るとき（シークバーなど）は、見えていても列を読み始めの端に置く', () {
      expect(target(300, jump: true), 300);
      expect(target(20, jump: true), 20);
    });
  });

  group('ColumnStrip.pageTarget（画面1枚ぶん動く行き先）', () {
    // 画面の幅 300、動ける範囲 0〜500
    double? target(double pixels, int direction) => ColumnStrip.pageTarget(
      pixels: pixels,
      viewport: 300,
      min: 0,
      max: 500,
      direction: direction,
    );

    test('画面の幅の 9 割だけ動く（少し重ねる）', () {
      expect(target(100, 1), 370);
      expect(target(400, -1), 130);
    });

    test('端を越えない', () {
      expect(target(400, 1), 500);
      expect(target(100, -1), 0);
    });

    test('端にいて動けなければ null', () {
      expect(target(500, 1), isNull);
      expect(target(0, -1), isNull);
      // 1 に満たない動きは、動けないのと同じ
      expect(target(499.5, 1), isNull);
    });
  });
}
