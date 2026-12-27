import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tategaki/src/layout/column.dart';
import 'package:tategaki/src/layout/tategaki_column_engine.dart';
import 'package:tategaki/src/layout/tategaki_layout.dart';
import 'package:tategaki/src/painting/tategaki_column_painter.dart';
import 'package:tategaki/tategaki.dart';

/// 縦書きの表示で、画面の上の場所から、そこに描かれている要素を求められる
/// ことを確かめる。
void main() {
  const style = TextStyle(fontSize: 16);
  const boxSize = Size(300, 200);
  // 画面の左上から少し離して置く（画面全体での場所を直しているかを見る）
  const origin = Offset(40, 30);

  final longText = List.filled(60, 'あいうえおかきくけこ').join();

  Widget frame(Widget child, {TextDirection direction = TextDirection.rtl}) =>
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.only(left: origin.dx, top: origin.dy),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(
                size: boxSize,
                child: Directionality(
                  textDirection: direction,
                  child: DefaultTextStyle(style: style, child: child),
                ),
              ),
            ),
          ),
        ),
      );

  group('TategakiText（スクロール表示）', () {
    final columnPaints = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint && widget.painter is TategakiColumnPainter,
    );

    Future<TategakiLocator> pumpScroll(
      WidgetTester tester,
      String text, {
      TextDirection direction = TextDirection.rtl,
    }) async {
      final locator = TategakiLocator();
      await tester.pumpWidget(
        frame(
          TategakiText(
            TategakiParser.parse(text),
            height: boxSize.height,
            locator: locator,
          ),
          direction: direction,
        ),
      );
      await tester.pumpAndSettle();
      return locator;
    }

    /// 画面に全部見えている列ごとに、実際に描かれている場所と、列の中身。
    List<({Rect rect, TategakiColumn column})> visibleColumns(
      WidgetTester tester,
    ) {
      final box = origin & boxSize;
      return [
            for (final element in columnPaints.evaluate())
              (
                rect: tester.getRect(find.byWidget(element.widget)),
                column:
                    ((element.widget as CustomPaint).painter!
                            as TategakiColumnPainter)
                        .column,
              ),
          ]
          .where((c) => c.rect.left >= box.left && c.rect.right <= box.right)
          .toList();
    }

    /// 見えている列の文字を1つずつたたき、その要素が返ることを確かめる。
    void expectEveryGlyphIsFound(
      TategakiLocator locator,
      List<({Rect rect, TategakiColumn column})> columns,
    ) {
      expect(columns.length, greaterThan(3));
      for (final (:rect, :column) in columns) {
        for (final placed in column.placedItems) {
          final point = Offset(
            rect.center.dx,
            rect.top + placed.inlineOffset + placed.item.advance / 2,
          );
          expect(
            locator.elementAt(point),
            placed.elementIndex,
            reason: '$point（要素 ${placed.elementIndex}）',
          );
        }
      }
    }

    testWidgets('描かれている文字をたたくと、その要素', (tester) async {
      final locator = await pumpScroll(tester, longText);

      expectEveryGlyphIsFound(locator, visibleColumns(tester));
    });

    testWidgets('読み進めた先でも、見えている文字の要素になる', (tester) async {
      final locator = await pumpScroll(tester, longText);
      final before = visibleColumns(tester).first.column.firstElementIndex;

      // 右へ払って読み進める（縦書きは右から左へ進む）
      await tester.drag(find.byType(TategakiText), const Offset(260, 0));
      await tester.pumpAndSettle();

      final columns = visibleColumns(tester);
      expect(columns.first.column.firstElementIndex, isNot(before));
      expectEveryGlyphIsFound(locator, columns);
    });

    testWidgets('左から並べる向きでも、描かれている文字の要素になる', (tester) async {
      final locator = await pumpScroll(
        tester,
        longText,
        direction: TextDirection.ltr,
      );

      expectEveryGlyphIsFound(locator, visibleColumns(tester));
    });

    testWidgets('列の上下の外は、その列の端の文字', (tester) async {
      final locator = await pumpScroll(tester, longText);
      final first = visibleColumns(tester).first;

      expect(
        locator.elementAt(Offset(first.rect.center.dx, origin.dy - 20)),
        first.column.firstElementIndex,
      );
      expect(
        locator.elementAt(Offset(first.rect.center.dx, origin.dy + 500)),
        first.column.lastElementIndex,
      );
    });

    testWidgets('最後の列より先には、要素が無い', (tester) async {
      // 2列で終わる短い本文
      final locator = await pumpScroll(tester, 'あいうえおかきくけこさしすせ');
      final columns = visibleColumns(tester);
      expect(columns.length, lessThan(4));
      final last = columns.reduce((a, b) => a.rect.left < b.rect.left ? a : b);

      expect(
        locator.elementAt(Offset(last.rect.left - 5, origin.dy + 8)),
        isNull,
      );
      // 列の上なら取れる
      expect(
        locator.elementAt(Offset(last.rect.center.dx, origin.dy + 8)),
        last.column.firstElementIndex,
      );
    });

    testWidgets('表示から外れたら、何も返さない', (tester) async {
      final locator = await pumpScroll(tester, longText);
      final point = visibleColumns(tester).first.rect.center;
      expect(locator.elementAt(point), isNotNull);
      expect(locator.isAttached, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(locator.elementAt(point), isNull);
      // 外れた部品を、つかんだままにしない
      expect(locator.isAttached, isFalse);
    });

    testWidgets('窓口を取り替えたら、新しいほうだけが答える', (tester) async {
      final old = await pumpScroll(tester, longText);
      final point = visibleColumns(tester).first.rect.center;

      final replaced = await pumpScroll(tester, longText);

      expect(old.elementAt(point), isNull);
      expect(replaced.elementAt(point), isNotNull);
    });

    testWidgets('本文が空なら、何も返さない', (tester) async {
      final locator = await pumpScroll(tester, '');

      expect(locator.elementAt(origin + const Offset(100, 50)), isNull);
    });
  });

  group('TategakiTextPaged（ページ送りの表示）', () {
    const padding = EdgeInsets.fromLTRB(12, 10, 8, 14);
    final pageSize = Size(
      boxSize.width - padding.horizontal,
      boxSize.height - padding.vertical,
    );

    Future<TategakiLocator> pumpPaged(
      WidgetTester tester,
      String text, {
      PageController? controller,
    }) async {
      final locator = TategakiLocator();
      await tester.pumpWidget(
        frame(
          TategakiTextPaged(
            TategakiParser.parse(text),
            width: boxSize.width,
            height: boxSize.height,
            padding: padding,
            controller: controller,
            locator: locator,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return locator;
    }

    /// 部品と同じ入力で、[page] 番目のページの列を組み立てる。
    TategakiMetrics pageOf(String text, int page) {
      final elements = TategakiParser.parse(text);
      TategakiColumnEngine engine() => TategakiColumnEngine(
        elements: elements,
        maxHeight: pageSize.height,
        textStyle: style,
      );
      final boundary = TategakiLayout.paginate(
        engine: engine(),
        maxWidth: pageSize.width,
      )[page];
      final restarted = engine()..restartFrom(boundary.start);
      return TategakiMetrics(
        columns: [
          for (var i = 0; i < boundary.columnCount; i++)
            restarted.computeNextColumn()!,
        ],
        size: Size(boundary.width, pageSize.height),
      );
    }

    /// ページ [metrics] の文字を1つずつたたき、その要素が返ることを確かめる。
    void expectEveryGlyphIsFound(
      TategakiLocator locator,
      TategakiMetrics metrics,
    ) {
      final lefts = TategakiLayout.columnLefts(metrics, pageSize.width);
      final pageOrigin = origin + padding.topLeft;
      expect(metrics.columns, isNotEmpty);
      for (var i = 0; i < metrics.columns.length; i++) {
        final column = metrics.columns[i];
        for (final placed in column.placedItems) {
          final point =
              pageOrigin +
              Offset(
                lefts[i] + column.width / 2,
                placed.inlineOffset + placed.item.advance / 2,
              );
          expect(
            locator.elementAt(point),
            placed.elementIndex,
            reason: '列 $i の要素 ${placed.elementIndex}（$point）',
          );
        }
      }
    }

    testWidgets('描かれている文字をたたくと、その要素', (tester) async {
      final locator = await pumpPaged(tester, longText);

      expectEveryGlyphIsFound(locator, pageOf(longText, 0));
    });

    testWidgets('めくった先のページでも、そのページの文字の要素になる', (tester) async {
      final controller = PageController();
      addTearDown(controller.dispose);
      final locator = await pumpPaged(
        tester,
        longText,
        controller: controller,
      );

      controller.jumpToPage(2);
      await tester.pumpAndSettle();

      final page = pageOf(longText, 2);
      expect(
        page.columns.first.firstElementIndex,
        greaterThan(pageOf(longText, 0).columns.last.lastElementIndex!),
      );
      expectEveryGlyphIsFound(locator, page);
    });

    testWidgets('中央に寄せた短いページでも、描かれている場所で求める', (tester) async {
      const short = 'あいうえおかきくけこさしすせ';
      final locator = await pumpPaged(tester, short);
      final page = pageOf(short, 0);

      // 列がページの幅より狭いので、左右に余白ができる
      expect(page.size.width, lessThan(pageSize.width / 2));
      expectEveryGlyphIsFound(locator, page);
    });

    testWidgets('列の並びの左右の余白には、要素が無い', (tester) async {
      const short = 'あいうえおかきくけこさしすせ';
      final locator = await pumpPaged(tester, short);
      final pageOrigin = origin + padding.topLeft;

      expect(locator.elementAt(pageOrigin + const Offset(4, 20)), isNull);
      expect(
        locator.elementAt(pageOrigin + Offset(pageSize.width - 4, 20)),
        isNull,
      );
    });

    testWidgets('列の上下の余白は、その列の端の文字', (tester) async {
      final locator = await pumpPaged(tester, longText);
      final page = pageOf(longText, 0);
      final lefts = TategakiLayout.columnLefts(page, pageSize.width);
      final column = page.columns.first;
      final x = origin.dx + padding.left + lefts.first + column.width / 2;

      // 上の余白の中
      expect(
        locator.elementAt(Offset(x, origin.dy + 3)),
        column.firstElementIndex,
      );
      // 下の余白の中
      expect(
        locator.elementAt(Offset(x, origin.dy + boxSize.height - 3)),
        column.lastElementIndex,
      );
    });

    testWidgets('表示から外れたら、何も返さない', (tester) async {
      final locator = await pumpPaged(tester, longText);
      final point = origin + padding.topLeft + Offset(pageSize.width - 8, 8);
      expect(locator.elementAt(point), isNotNull);
      expect(locator.isAttached, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(locator.elementAt(point), isNull);
      // 外れた部品を、つかんだままにしない
      expect(locator.isAttached, isFalse);
    });

    testWidgets('窓口を取り替えたら、新しいほうだけが答える', (tester) async {
      final old = await pumpPaged(tester, longText);
      final point = origin + padding.topLeft + Offset(pageSize.width - 8, 8);

      final replaced = await pumpPaged(tester, longText);

      expect(old.isAttached, isFalse);
      expect(replaced.elementAt(point), isNotNull);
    });
  });

  group('TategakiLocator', () {
    test('どの表示にもつながっていなければ null', () {
      expect(TategakiLocator().elementAt(Offset.zero), isNull);
    });
  });
}
