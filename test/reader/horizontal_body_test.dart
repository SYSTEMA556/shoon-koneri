import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/body_range.dart';
import 'package:novelty/reader/horizontal_body.dart';

void main() {
  // 並べるものを、読める形に書き出す（種類@先頭の本文位置:中身。色を付けるものには *）
  String describe(BodyPiece piece) => switch (piece) {
    BodyText(:final start, :final text, :final highlighted) =>
      '文@$start:$text${highlighted ? '*' : ''}',
    BodyRuby(:final start, :final base, :final ruby, :final highlighted) =>
      'ルビ@$start:$base/$ruby${highlighted ? '*' : ''}',
    BodyKenten(:final start, :final base, :final mark, :final highlighted) =>
      '傍点@$start:$base/$mark${highlighted ? '*' : ''}',
    BodyLineBreak(:final start) => '改行@$start',
    BodyAnchor(:final start) => '目印@$start',
  };

  group('layoutHorizontalBody（本文を、横書きで並べるものに直す）', () {
    // 本文位置: 一二三 = 0〜2、漢字（ルビ）= 3〜4、四五 = 5〜6、強調（傍点）= 7〜8、
    // 改行 = 9、六七八。= 10〜13
    final elements = <NovelContentElement>[
      NovelContentElement.plainText('一二三'),
      NovelContentElement.rubyText('漢字', 'かんじ'),
      NovelContentElement.plainText('四五'),
      NovelContentElement.kenten('強調', '﹅'),
      NovelContentElement.newLine(),
      NovelContentElement.plainText('六七八。'),
    ];

    List<String> layout({
      bool ruby = true,
      BodyRange? highlight,
      bool anchored = true,
    }) => [
      for (final piece in layoutHorizontalBody(
        elements,
        isRubyEnabled: ruby,
        highlight: highlight,
        anchored: anchored,
      ))
        describe(piece),
    ];

    const plain = [
      '文@0:一二三',
      'ルビ@3:漢字/かんじ',
      '文@5:四五',
      '傍点@7:強調/﹅',
      '改行@9',
      '文@10:六七八。',
    ];

    test('本文の要素を順に並べ、先頭の本文位置を数える', () {
      expect(layout(), plain);
    });

    test('ルビを消しているときは、親文字だけを地の文として並べる（数え方は同じ）', () {
      expect(layout(ruby: false), [
        '文@0:一二三',
        '文@3:漢字',
        '文@5:四五',
        '傍点@7:強調/﹅',
        '改行@9',
        '文@10:六七八。',
      ]);
    });

    test('中身の無い地の文は、並べない', () {
      final pieces = layoutHorizontalBody([
        NovelContentElement.plainText(''),
        NovelContentElement.plainText('あ'),
      ], isRubyEnabled: true);

      expect(pieces.map(describe), ['文@0:あ']);
    });

    test('地の文は、範囲の前・中・後に切り、中の頭に目印を置く', () {
      expect(layout(highlight: const BodyRange(1, 2)), [
        '文@0:一',
        '目印@1',
        '文@1:二*',
        '文@2:三',
        ...plain.skip(1),
      ]);
      // 要素の頭から終わりまでなら、切らない
      expect(layout(highlight: const BodyRange(0, 3)), [
        '目印@0',
        '文@0:一二三*',
        ...plain.skip(1),
      ]);
    });

    test('ルビ・傍点は、範囲がかかれば丸ごと色を付ける（途中では切らない）', () {
      expect(layout(highlight: const BodyRange(2, 4)), [
        '文@0:一二',
        '目印@2',
        '文@2:三*',
        'ルビ@3:漢字/かんじ*',
        '文@5:四五',
        '傍点@7:強調/﹅',
        '改行@9',
        '文@10:六七八。',
      ]);
      expect(layout(highlight: const BodyRange(6, 8)), [
        '文@0:一二三',
        'ルビ@3:漢字/かんじ',
        '文@5:四',
        '目印@6',
        '文@6:五*',
        '傍点@7:強調/﹅*',
        '改行@9',
        '文@10:六七八。',
      ]);
    });

    test('範囲がルビ・傍点の中から始まるときは、その手前に目印を置く', () {
      // 親文字の2文字目から始まる範囲。目印の本文位置は、範囲の頭
      expect(layout(highlight: const BodyRange(4, 6)), [
        '文@0:一二三',
        '目印@4',
        'ルビ@3:漢字/かんじ*',
        '文@5:四*',
        '文@6:五',
        '傍点@7:強調/﹅',
        '改行@9',
        '文@10:六七八。',
      ]);
      expect(layout(highlight: const BodyRange(8, 9)), [
        '文@0:一二三',
        'ルビ@3:漢字/かんじ',
        '文@5:四五',
        '目印@8',
        '傍点@7:強調/﹅*',
        '改行@9',
        '文@10:六七八。',
      ]);
    });

    test('ルビを消しているときも、親文字は丸ごと色を付ける', () {
      expect(layout(ruby: false, highlight: const BodyRange(4, 6)), [
        '文@0:一二三',
        '目印@4',
        '文@3:漢字*',
        '文@5:四*',
        '文@6:五',
        '傍点@7:強調/﹅',
        '改行@9',
        '文@10:六七八。',
      ]);
    });

    test('改行には色を付けない。範囲が改行から始まるときは、その手前に目印を置く', () {
      expect(layout(highlight: const BodyRange(9, 11)), [
        '文@0:一二三',
        'ルビ@3:漢字/かんじ',
        '文@5:四五',
        '傍点@7:強調/﹅',
        '目印@9',
        '改行@9',
        '文@10:六*',
        '文@11:七八。',
      ]);
    });

    test('本文の終わりを越える範囲は終わりまで。本文の外の範囲は何も変えない', () {
      expect(layout(highlight: const BodyRange(12, 30)), [
        ...plain.take(5),
        '文@10:六七',
        '目印@12',
        '文@12:八。*',
      ]);
      expect(layout(highlight: const BodyRange(20, 25)), plain);
    });

    test('目印を置かない指定なら、色だけ付ける', () {
      expect(layout(highlight: const BodyRange(1, 2), anchored: false), [
        '文@0:一',
        '文@1:二*',
        '文@2:三',
        ...plain.skip(1),
      ]);
    });

    test('空の範囲は、範囲なしと同じ（色も目印も付けない）', () {
      // 地の文の中・ルビの頭・改行の頭の、どこに当たっても同じ
      expect(layout(highlight: const BodyRange(1, 1)), plain);
      expect(layout(highlight: const BodyRange(3, 3)), plain);
      expect(layout(highlight: const BodyRange(9, 9)), plain);
      expect(layout(highlight: const BodyRange(5, 4)), plain);
    });

    test('並べた文字の中で占める長さは、地の文は文字数、ほかは 1', () {
      final pieces = layoutHorizontalBody(
        elements,
        isRubyEnabled: true,
        highlight: const BodyRange(1, 2),
      );

      // 文:一 / 目印 / 文:二 / 文:三 / ルビ / 文:四五 / 傍点 / 改行 / 文:六七八。
      expect(
        [for (final p in pieces) p.shownLength],
        [1, 1, 1, 1, 1, 2, 1, 1, 4],
      );
    });
  });

  group('SpanOffsets（並べた文字の中での位置と、本文位置の対応）', () {
    SpanOffsets offsetsOf(
      List<NovelContentElement> elements, {
      bool isRubyEnabled = true,
      BodyRange? highlight,
    }) => SpanOffsets.of(
      layoutHorizontalBody(
        elements,
        isRubyEnabled: isRubyEnabled,
        highlight: highlight,
      ),
    );

    /// 並べた文字の位置 0 から順に、本文位置を並べる。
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
      final offsets = offsetsOf([
        PlainText('abcdef'),
      ], highlight: const BodyRange(2, 4));

      // 表示: a b [目印] c d e f
      expect(offsets.length, 7);
      expect(table(offsets), [0, 1, 2, 2, 3, 4, 5]);
    });

    test('色を付ける範囲がルビから始まっても、後ろの位置は合う', () {
      final offsets = offsetsOf([
        PlainText('ab'),
        RubyText('漢字', 'かんじ'),
        PlainText('cd'),
      ], highlight: const BodyRange(2, 5));

      // 表示: a b [目印] [漢字] c d
      expect(table(offsets), [0, 1, 2, 2, 4, 5]);
    });

    test('範囲の外は null', () {
      final offsets = offsetsOf([PlainText('あいう')]);

      expect(offsets.bodyOffsetAt(-1), isNull);
      expect(offsets.bodyOffsetAt(3), isNull);
    });

    test('何も並べていなければ、長さ 0 で、どこも null', () {
      final offsets = offsetsOf(const []);

      expect(offsets.length, 0);
      expect(offsets.bodyOffsetAt(0), isNull);
    });
  });

  group('SpanOffsets.bodyOffsetAtCaret（文字と文字の間の位置から、文字を決める）', () {
    // 表示: a b [漢字] c ↵（本文位置 0・1・2・4・5）
    final offsets = SpanOffsets.of(
      layoutHorizontalBody([
        PlainText('ab'),
        RubyText('漢字', 'かんじ'),
        PlainText('c'),
        NewLine(),
      ], isRubyEnabled: true),
    );

    int? at(int offset, [TextAffinity affinity = TextAffinity.downstream]) =>
        offsets.bodyOffsetAtCaret(
          TextPosition(offset: offset, affinity: affinity),
        );

    test('後ろ寄りの位置は、その位置の文字', () {
      expect([at(0), at(1), at(2), at(3)], [0, 1, 2, 4]);
    });

    test('手前寄りの位置（文字の右半分をたたいたとき）は、1つ手前の文字', () {
      expect(
        [
          at(1, TextAffinity.upstream),
          at(2, TextAffinity.upstream),
          at(3, TextAffinity.upstream),
          at(4, TextAffinity.upstream),
        ],
        [0, 1, 2, 4],
      );
    });

    test('端を越える位置は、端の文字に収める', () {
      // 先頭の手前寄り（-1 になる）は、先頭の文字
      expect(at(0, TextAffinity.upstream), 0);
      // 終わりの次（5）は、最後の位置（改行）＝その行の最後の文字
      expect(at(5), 4);
      expect(at(9), 4);
    });

    test('何も並べていなければ null', () {
      final empty = SpanOffsets.of(const []);

      expect(empty.bodyOffsetAtCaret(const TextPosition(offset: 0)), isNull);
    });
  });
}
