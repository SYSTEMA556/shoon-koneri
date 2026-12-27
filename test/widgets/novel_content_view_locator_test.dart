import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/body_range.dart';
import 'package:novelty/reader/reader_text_locator.dart';
import 'package:novelty/widgets/novel_content_view.dart';
import 'package:novelty/widgets/ruby_text_widget.dart';

/// 横書きの本文で、画面の上の場所から本文位置を求められることを確かめる。
void main() {
  const style = TextStyle(fontSize: 20);

  group('SpanOffsets（表示用の文字の位置と、本文位置の対応）', () {
    SpanOffsets offsetsOf(
      List<NovelContentElement> elements, {
      bool isRubyEnabled = true,
      int? highlightStart,
      int? highlightEnd,
    }) => NovelContentView.layoutSpans(
      elements,
      style,
      isRubyEnabled: isRubyEnabled,
      highlight: highlightStart == null || highlightEnd == null
          ? null
          : BodyHighlight(
              BodyRange(highlightStart, highlightEnd),
              Colors.yellow,
            ),
      anchorKey: highlightStart == null ? null : GlobalKey(),
    ).offsets;

    /// 表示用の位置 0 から順に、本文位置を並べる。
    List<int?> table(SpanOffsets offsets) => [
      for (var i = 0; i < offsets.length; i++) offsets.bodyOffsetAt(i),
    ];

    test('地の文だけなら、表示の位置がそのまま本文位置', () {
      final offsets = offsetsOf([PlainText('あいう')]);

      expect(offsets.length, 3);
      expect(table(offsets), [0, 1, 2]);
    });

    test('ルビは1つの埋め込みで、親文字の先頭。後ろは親文字の長さぶん進む', () {
      final offsets = offsetsOf([
        PlainText('ab'),
        RubyText('漢字', 'かんじ'),
        PlainText('cd'),
      ]);

      // 表示: a b [漢字] c d
      expect(table(offsets), [0, 1, 2, 4, 5]);
    });

    test('ルビを出さない設定では、親文字がそのまま並ぶ', () {
      final offsets = offsetsOf([
        PlainText('ab'),
        RubyText('漢字', 'かんじ'),
        PlainText('cd'),
      ], isRubyEnabled: false);

      expect(table(offsets), [0, 1, 2, 3, 4, 5]);
    });

    test('傍点も1つの埋め込みで、親文字の先頭', () {
      final offsets = offsetsOf([
        PlainText('a'),
        Kenten('強調', '・'),
        PlainText('b'),
      ]);

      // 表示: a [強調] b
      expect(table(offsets), [0, 1, 3]);
    });

    test('行の終わり（改行の位置）は、その行の最後の文字', () {
      final offsets = offsetsOf([
        PlainText('あい'),
        NewLine(),
        PlainText('う'),
      ]);

      // 表示: あ い ↵ う
      expect(table(offsets), [0, 1, 1, 3]);
    });

    test('空の行には、文字が無い', () {
      final offsets = offsetsOf([
        PlainText('あ'),
        NewLine(),
        NewLine(),
        PlainText('い'),
      ]);

      // 表示: あ ↵ ↵ い（2つ目の改行が、空の行）
      expect(table(offsets), [0, 0, null, 3]);
    });

    test('先頭が改行なら、そこには文字が無い', () {
      final offsets = offsetsOf([NewLine(), PlainText('あ')]);

      expect(table(offsets), [null, 1]);
    });

    test('色を付けている間は、目印の埋め込みのぶんだけ表示の位置がずれる', () {
      final offsets = offsetsOf(
        [PlainText('abcdef')],
        highlightStart: 2,
        highlightEnd: 4,
      );

      // 表示: a b [目印] c d e f
      expect(offsets.length, 7);
      expect(table(offsets), [0, 1, 2, 2, 3, 4, 5]);
    });

    test('色を付ける範囲がルビから始まっても、後ろの位置は合う', () {
      final offsets = offsetsOf(
        [PlainText('ab'), RubyText('漢字', 'かんじ'), PlainText('cd')],
        highlightStart: 2,
        highlightEnd: 5,
      );

      // 表示: a b [目印] [漢字] c d
      expect(table(offsets), [0, 1, 2, 2, 4, 5]);
    });

    test('範囲の外は null', () {
      final offsets = offsetsOf([PlainText('あいう')]);

      expect(offsets.bodyOffsetAt(-1), isNull);
      expect(offsets.bodyOffsetAt(3), isNull);
    });

    test('並べた文字（spans）は、今までと同じ', () {
      final elements = <NovelContentElement>[
        PlainText('これは'),
        RubyText('テスト', 'てすと'),
        NewLine(),
      ];

      final spans = NovelContentView.buildSpans(elements, style);
      final layout = NovelContentView.layoutSpans(elements, style);

      expect(layout.spans, hasLength(spans.length));
      expect(layout.offsets.length, 5);
    });
  });

  group('たたいた場所の本文位置', () {
    /// 画面の左上に、幅 [width] で本文を置く。文字は 20×20 の升目に並ぶ
    /// （テスト用のフォントは、どの文字も正方形）。
    Future<ReaderTextLocator> pumpView(
      WidgetTester tester,
      List<NovelContentElement> elements, {
      double width = 200,
      bool isRubyEnabled = false,
      int? highlightStart,
      int? highlightEnd,
      ScrollController? scroll,
    }) async {
      final locator = ReaderTextLocator();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: SingleChildScrollView(
                  controller: scroll,
                  child: DefaultTextStyle(
                    style: const TextStyle(fontSize: 20, height: 1),
                    child: NovelContentView(
                      elements: elements,
                      isRubyEnabled: isRubyEnabled,
                      highlight: highlightStart == null || highlightEnd == null
                          ? null
                          : BodyHighlight(
                              BodyRange(highlightStart, highlightEnd),
                              Colors.yellow,
                            ),
                      locator: locator,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return locator;
    }

    final twoLines = <NovelContentElement>[
      PlainText('あいうえお'),
      NewLine(),
      PlainText('かきくけこ'),
    ];

    testWidgets('文字の上をたたくと、その文字の本文位置', (tester) async {
      final locator = await pumpView(tester, twoLines);

      // 1行目
      expect(locator.bodyOffsetAt(const Offset(5, 10)), 0);
      expect(locator.bodyOffsetAt(const Offset(25, 10)), 1);
      expect(locator.bodyOffsetAt(const Offset(95, 10)), 4);
      // 2行目（改行のぶん、1つ進む）
      expect(locator.bodyOffsetAt(const Offset(5, 30)), 6);
      expect(locator.bodyOffsetAt(const Offset(85, 30)), 10);
    });

    testWidgets('文字の右半分をたたいても、その文字（次の文字にならない）', (tester) async {
      final locator = await pumpView(tester, twoLines);

      expect(locator.bodyOffsetAt(const Offset(18, 10)), 0);
      expect(locator.bodyOffsetAt(const Offset(38, 10)), 1);
      // 行の最後の文字の右半分
      expect(locator.bodyOffsetAt(const Offset(98, 10)), 4);
    });

    testWidgets('行の終わりより右をたたくと、その行の最後の文字', (tester) async {
      final locator = await pumpView(tester, twoLines);

      expect(locator.bodyOffsetAt(const Offset(150, 10)), 4);
      expect(locator.bodyOffsetAt(const Offset(150, 30)), 10);
    });

    testWidgets('折り返した行でも、その行の文字になる', (tester) async {
      final locator = await pumpView(
        tester,
        [PlainText('あいうえおかきくけこ')],
        width: 100,
      );

      // 5文字で折り返す
      expect(locator.bodyOffsetAt(const Offset(95, 10)), 4);
      expect(locator.bodyOffsetAt(const Offset(5, 30)), 5);
      expect(locator.bodyOffsetAt(const Offset(95, 30)), 9);
    });

    testWidgets('空の行をたたいても、文字は無い', (tester) async {
      final locator = await pumpView(tester, [
        PlainText('あい'),
        NewLine(),
        NewLine(),
        PlainText('うえ'),
      ]);

      expect(locator.bodyOffsetAt(const Offset(5, 30)), isNull);
      // 前後の行は取れる
      expect(locator.bodyOffsetAt(const Offset(5, 10)), 0);
      expect(locator.bodyOffsetAt(const Offset(5, 50)), 4);
    });

    testWidgets('本文の上下の外をたたいても、文字は無い', (tester) async {
      final locator = await pumpView(tester, twoLines);

      expect(locator.bodyOffsetAt(const Offset(5, 45)), isNull);
      expect(locator.bodyOffsetAt(const Offset(5, 300)), isNull);
      expect(locator.bodyOffsetAt(const Offset(5, -5)), isNull);
    });

    testWidgets('スクロールしていても、見えている場所の文字になる', (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final locator = await pumpView(
        tester,
        [
          for (var i = 0; i < 60; i++) ...[PlainText('あいうえお'), NewLine()],
        ],
        scroll: scroll,
      );

      scroll.jumpTo(40);
      await tester.pump();

      // 2行ぶん流したので、画面の1行目は、本文の3行目（1行が6文字ぶん）
      expect(locator.bodyOffsetAt(const Offset(5, 10)), 12);
      expect(locator.bodyOffsetAt(const Offset(25, 30)), 19);
    });

    testWidgets('ルビの上をたたくと、親文字の先頭。後ろの文字もずれない', (tester) async {
      final locator = await pumpView(
        tester,
        [PlainText('ab'), RubyText('漢字', 'かんじ'), PlainText('cd')],
        isRubyEnabled: true,
      );

      final ruby = tester.getRect(find.byType(RubySpan));
      expect(locator.bodyOffsetAt(ruby.center), 2);
      // ルビのすぐ右が c、その右が d
      expect(locator.bodyOffsetAt(ruby.centerRight + const Offset(5, 0)), 4);
      expect(locator.bodyOffsetAt(ruby.centerRight + const Offset(25, 0)), 5);
      expect(locator.bodyOffsetAt(ruby.centerLeft - const Offset(5, 0)), 1);
    });

    testWidgets('読み上げ中の色が付いていても、位置はずれない', (tester) async {
      final locator = await pumpView(
        tester,
        twoLines,
        highlightStart: 1,
        highlightEnd: 3,
      );

      expect(locator.bodyOffsetAt(const Offset(5, 10)), 0);
      expect(locator.bodyOffsetAt(const Offset(25, 10)), 1);
      expect(locator.bodyOffsetAt(const Offset(65, 10)), 3);
      expect(locator.bodyOffsetAt(const Offset(5, 30)), 6);
    });

    testWidgets('本文が画面から外れたら、求め方も外す', (tester) async {
      final locator = await pumpView(tester, twoLines);
      expect(locator.bodyOffsetAt(const Offset(5, 10)), 0);
      expect(locator.isAttached, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(locator.bodyOffsetAt(const Offset(5, 10)), isNull);
      // 外れた部品を、つかんだままにしない
      expect(locator.isAttached, isFalse);
    });

    testWidgets('窓口を渡さなければ、何も登録しない', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NovelContentView(elements: twoLines)),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('ReaderTextLocator', () {
    test('登録が無ければ null', () {
      expect(ReaderTextLocator().bodyOffsetAt(Offset.zero), isNull);
    });

    test('登録した求め方に、場所をそのまま渡す', () {
      final locator = ReaderTextLocator();
      final asked = <Offset>[];
      locator.attach((position) {
        asked.add(position);
        return 42;
      });

      expect(locator.bodyOffsetAt(const Offset(3, 4)), 42);
      expect(asked, [const Offset(3, 4)]);
    });

    test('あとから登録したものが使われ、古い登録を外しても残る', () {
      final locator = ReaderTextLocator();
      final detachOld = locator.attach((_) => 1);
      locator.attach((_) => 2);

      // 表示の切り替えで、新しい部品の登録のあとに古い部品の後始末が来る
      detachOld();

      expect(locator.bodyOffsetAt(Offset.zero), 2);
    });

    test('外したら null に戻る', () {
      final locator = ReaderTextLocator();
      locator.attach((_) => 1)();

      expect(locator.bodyOffsetAt(Offset.zero), isNull);
    });
  });
}
