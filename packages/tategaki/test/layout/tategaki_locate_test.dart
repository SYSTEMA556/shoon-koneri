import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tategaki/src/layout/column.dart';
import 'package:tategaki/src/layout/tategaki_layout.dart';
import 'package:tategaki/tategaki.dart';

/// 列の並びの中の場所から、そこに描かれる要素を求める計算を確かめる。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const style = TextStyle(fontSize: 16);

  // 高さ 80 の列に、文字を並べる（1列に入りきらないので、何列かに分かれる）
  TategakiMetrics layoutOf(String text) => TategakiLayout.calculate(
    elements: TategakiParser.parse(text),
    maxHeight: 80,
    textStyle: style,
  );

  // 幅だけを持つ、中身の無い列
  TategakiColumn blank(double width) =>
      TategakiColumn(placedItems: const [], width: width, baseWidth: width);

  group('TategakiColumn.elementAt（列の中の、縦の場所の要素）', () {
    final column = layoutOf('あいうえおかきくけこ').columns.first;

    test('文字の上なら、その要素', () {
      expect(column.placedItems.length, greaterThan(2));
      for (final placed in column.placedItems) {
        final middle = placed.inlineOffset + placed.item.advance / 2;
        expect(column.elementAt(middle), placed.elementIndex);
      }
    });

    test('文字の境目は、下の文字に入る', () {
      final second = column.placedItems[1];

      expect(column.elementAt(second.inlineOffset), second.elementIndex);
      expect(
        column.elementAt(second.inlineOffset - 0.01),
        column.placedItems[0].elementIndex,
      );
    });

    test('最初の文字より上・最後の文字より下は、端の文字', () {
      expect(column.elementAt(-50), column.firstElementIndex);
      expect(column.elementAt(1000), column.lastElementIndex);
    });

    test('空の列には、要素が無い', () {
      expect(blank(16).elementAt(10), isNull);
    });

    test('元の要素が分からない文字は、要素なしとして扱う', () {
      final item = column.placedItems.first.item;
      final unknown = TategakiColumn(
        placedItems: [
          TategakiPlacedItem(item: item, inlineOffset: 0, blockOffset: 0),
        ],
        width: 16,
        baseWidth: 16,
      );

      expect(unknown.elementAt(4), isNull);
    });
  });

  group('TategakiLayout.columnIndexAt（読み始めの端からの距離にある列）', () {
    const widths = [20.0, 30.0, 20.0];

    test('距離を含む列の番号を返す', () {
      expect(TategakiLayout.columnIndexAt(0, widths), 0);
      expect(TategakiLayout.columnIndexAt(19.9, widths), 0);
      expect(TategakiLayout.columnIndexAt(20, widths), 1);
      expect(TategakiLayout.columnIndexAt(49.9, widths), 1);
      expect(TategakiLayout.columnIndexAt(50, widths), 2);
      expect(TategakiLayout.columnIndexAt(69.9, widths), 2);
    });

    test('読み始めの端より手前と、最後の列より先は、列が無い', () {
      expect(TategakiLayout.columnIndexAt(-0.1, widths), isNull);
      expect(TategakiLayout.columnIndexAt(70, widths), isNull);
      expect(TategakiLayout.columnIndexAt(5, const []), isNull);
    });

    test('列の幅は、要るぶんだけ読む（先の列まで計算させない）', () {
      var read = 0;
      final lazy = Iterable<double>.generate(1000, (_) {
        read++;
        return 20;
      });

      expect(TategakiLayout.columnIndexAt(45, lazy), 2);
      expect(read, 3);
    });
  });

  group('TategakiLayout.columnLefts（ページの中の、列の左端）', () {
    test('中身がページより狭ければ、中央に寄せて右から並べる', () {
      final metrics = TategakiMetrics(
        columns: [blank(20), blank(30)],
        size: const Size(50, 100),
      );

      // 余白は左右に 25 ずつ。1列目は右から 25 の所で終わる
      expect(TategakiLayout.columnLefts(metrics, 100), [55, 25]);
    });

    test('中身がページより広ければ、右の端から並べる', () {
      final metrics = TategakiMetrics(
        columns: [blank(20), blank(30)],
        size: const Size(50, 100),
      );

      expect(TategakiLayout.columnLefts(metrics, 40), [20, -10]);
    });

    test('列が無ければ空', () {
      const metrics = TategakiMetrics(columns: [], size: Size.zero);

      expect(TategakiLayout.columnLefts(metrics, 100), isEmpty);
    });
  });

  group('TategakiLayout.elementAt（ページの中の場所の要素）', () {
    final metrics = layoutOf('あいうえおかきくけこさしすせそ');
    const pageWidth = 200.0;
    final lefts = TategakiLayout.columnLefts(metrics, pageWidth);

    test('列の上の文字なら、その要素', () {
      expect(metrics.columns.length, greaterThan(1));
      for (var i = 0; i < metrics.columns.length; i++) {
        final column = metrics.columns[i];
        for (final placed in column.placedItems) {
          final point = Offset(
            lefts[i] + column.width / 2,
            placed.inlineOffset + placed.item.advance / 2,
          );
          expect(
            TategakiLayout.elementAt(metrics, point, pageWidth: pageWidth),
            placed.elementIndex,
            reason: '列 $i の ${placed.elementIndex} 番目',
          );
        }
      }
    });

    test('列の左の端は、その列に入る', () {
      final column = metrics.columns[1];

      expect(
        TategakiLayout.elementAt(
          metrics,
          Offset(lefts[1], 0),
          pageWidth: pageWidth,
        ),
        column.firstElementIndex,
      );
    });

    test('列の並びの左右の外には、要素が無い', () {
      final right = lefts.first + metrics.columns.first.width;

      expect(
        TategakiLayout.elementAt(
          metrics,
          Offset(right, 8),
          pageWidth: pageWidth,
        ),
        isNull,
      );
      expect(
        TategakiLayout.elementAt(
          metrics,
          Offset(lefts.last - 0.1, 8),
          pageWidth: pageWidth,
        ),
        isNull,
      );
    });

    test('列の上下の外は、その列の端の文字', () {
      final column = metrics.columns.first;
      final x = lefts.first + column.width / 2;

      expect(
        TategakiLayout.elementAt(
          metrics,
          Offset(x, -30),
          pageWidth: pageWidth,
        ),
        column.firstElementIndex,
      );
      expect(
        TategakiLayout.elementAt(
          metrics,
          Offset(x, 900),
          pageWidth: pageWidth,
        ),
        column.lastElementIndex,
      );
    });
  });
}
