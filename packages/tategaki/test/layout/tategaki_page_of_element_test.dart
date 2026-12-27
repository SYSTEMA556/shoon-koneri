import 'package:flutter_test/flutter_test.dart';
import 'package:tategaki/src/layout/tategaki_column_engine.dart';
import 'package:tategaki/src/layout/tategaki_layout.dart';

/// ページの区切りの並びから、要素のあるページを探す計算を確かめる。
void main() {
  // 最初と最後の要素の位置だけを持つ、ページの区切り（空のページは null）
  TategakiPageBoundary page(int? first, int? last) => TategakiPageBoundary(
    start: const TategakiEngineState(0),
    columnCount: 1,
    width: 100,
    firstElementIndex: first,
    lastElementIndex: last,
  );

  group('TategakiLayout.pageOfElement（要素のあるページ）', () {
    // 3ページ。境目の要素は 216 番と 432 番
    final pages = [page(0, 215), page(216, 431), page(432, 599)];

    test('要素を含むページの番号を返す', () {
      expect(TategakiLayout.pageOfElement(pages, 0), 0);
      expect(TategakiLayout.pageOfElement(pages, 215), 0);
      expect(TategakiLayout.pageOfElement(pages, 216), 1);
      expect(TategakiLayout.pageOfElement(pages, 431), 1);
      expect(TategakiLayout.pageOfElement(pages, 432), 2);
      expect(TategakiLayout.pageOfElement(pages, 599), 2);
    });

    test('最後の要素より先は、ページが無い', () {
      expect(TategakiLayout.pageOfElement(pages, 600), isNull);
      expect(TategakiLayout.pageOfElement(const [], 0), isNull);
    });

    test('ページの数が多くても、どの要素も正しいページになる', () {
      // 1ページに 10 個ずつ、37 ページ
      final many = [for (var p = 0; p < 37; p++) page(p * 10, p * 10 + 9)];

      for (var element = 0; element < 370; element++) {
        expect(
          TategakiLayout.pageOfElement(many, element),
          element ~/ 10,
          reason: '要素 $element',
        );
      }
    });

    test('空のページ（空行だけ）は飛ばして、要素のあるページを返す', () {
      final withBlank = [page(0, 9), page(null, null), page(10, 19)];

      expect(TategakiLayout.pageOfElement(withBlank, 9), 0);
      expect(TategakiLayout.pageOfElement(withBlank, 10), 2);
      // 先頭が空のページでも同じ
      expect(
        TategakiLayout.pageOfElement([page(null, null), page(0, 9)], 0),
        1,
      );
      // 空のページしか無ければ、ページが無い
      expect(TategakiLayout.pageOfElement([page(null, null)], 0), isNull);
    });

    test('どのページにも入っていない要素は、その次の要素のあるページ', () {
      // 10 番の要素（改行など）は、どのページの範囲にも入っていない
      final gap = [page(0, 9), page(11, 19)];

      expect(TategakiLayout.pageOfElement(gap, 10), 1);
    });
  });
}
