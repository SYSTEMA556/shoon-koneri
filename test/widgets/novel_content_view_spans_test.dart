import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/body_range.dart';
import 'package:novelty/reader/horizontal_body.dart';
import 'package:novelty/widgets/kenten_text_widget.dart';
import 'package:novelty/widgets/novel_content_view.dart';
import 'package:novelty/widgets/ruby_text_widget.dart';

/// 横書きの本文を並べた結果（種類・文字・色を付けるか・目印）を確かめる。
void main() {
  const style = TextStyle(fontSize: 20);
  const color = Color(0xFFFFEE00);
  const anchorKey = ValueKey('目印');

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

  // 並びを、読める形に書き出す。色を付けたものには「*」を付ける
  List<String> describe(List<InlineSpan> spans) => [
    for (final span in spans)
      switch (span) {
        TextSpan(text: '\n') => '改行',
        TextSpan(:final text, :final style) =>
          '文:$text${style?.backgroundColor == null ? '' : '*'}',
        WidgetSpan(child: SizedBox(key: anchorKey)) => '目印',
        WidgetSpan(child: RubySpan(:final base, :final ruby)) =>
          'ルビ:$base/$ruby',
        WidgetSpan(child: KentenSpan(:final base, :final mark)) =>
          '傍点:$base/$mark',
        WidgetSpan(
          child: DecoratedBox(
            child: RubySpan(:final base, :final ruby),
          ),
        ) =>
          'ルビ:$base/$ruby*',
        WidgetSpan(
          child: DecoratedBox(
            child: KentenSpan(:final base, :final mark),
          ),
        ) =>
          '傍点:$base/$mark*',
        _ => '?${span.runtimeType}',
      },
  ];

  List<String> layout({
    bool ruby = true,
    int? start,
    int? end,
    Key? anchor = anchorKey,
  }) => describe(
    NovelContentView.buildSpans(
      elements,
      style,
      isRubyEnabled: ruby,
      highlight: start == null || end == null
          ? null
          : BodyHighlight(BodyRange(start, end), color),
      anchorKey: anchor,
    ),
  );

  const plain = ['文:一二三', 'ルビ:漢字/かんじ', '文:四五', '傍点:強調/﹅', '改行', '文:六七八。'];

  group('並べ方の計算（layoutHorizontalBody）との対応', () {
    // 並べた文字の中で、部品1つが占める長さ（埋め込みは 1）
    int shownLengthOf(InlineSpan span) => switch (span) {
      TextSpan(:final text?) => text.length,
      _ => 1,
    };

    test('並べるもの1つが、部品1つになる（順も、占める長さも同じ）', () {
      for (final ruby in [true, false]) {
        for (final range in const [
          null,
          BodyRange(1, 2),
          BodyRange(2, 4),
          BodyRange(4, 6),
          BodyRange(9, 11),
          BodyRange(0, 14),
        ]) {
          final pieces = layoutHorizontalBody(
            elements,
            isRubyEnabled: ruby,
            highlight: range,
          );
          final spans = NovelContentView.buildSpans(
            elements,
            style,
            isRubyEnabled: ruby,
            highlight: range == null ? null : BodyHighlight(range, color),
            anchorKey: anchorKey,
          );

          expect(
            [for (final span in spans) shownLengthOf(span)],
            [for (final piece in pieces) piece.shownLength],
            reason: 'ルビ=$ruby 範囲=$range',
          );
        }
      }
    });

    test('空の範囲を渡しても、色も目印も付けない', () {
      expect(layout(start: 3, end: 3), plain);
      expect(layout(start: 1, end: 1), plain);
    });
  });

  group('色を付けないとき', () {
    test('本文の要素を、そのままの順に並べる', () {
      expect(layout(), plain);
    });

    test('ルビを消しているときは、親文字だけを地の文として並べる', () {
      expect(layout(ruby: false), [
        '文:一二三',
        '文:漢字',
        '文:四五',
        '傍点:強調/﹅',
        '改行',
        '文:六七八。',
      ]);
    });
  });

  group('地の文に色を付ける', () {
    test('範囲の前・中・後に切り、中だけ色を付けて、その頭に目印を置く', () {
      expect(layout(start: 1, end: 2), [
        '文:一',
        '目印',
        '文:二*',
        '文:三',
        ...plain.skip(1),
      ]);
    });

    test('要素の頭から終わりまでなら、切らない', () {
      expect(layout(start: 0, end: 3), ['目印', '文:一二三*', ...plain.skip(1)]);
    });

    test('本文の終わりを越える範囲は、終わりまで', () {
      const expected = [
        '文:一二三',
        'ルビ:漢字/かんじ',
        '文:四五',
        '傍点:強調/﹅',
        '改行',
        '文:六七',
        '目印',
        '文:八。*',
      ];
      expect(layout(start: 12, end: 14), expected);
      expect(layout(start: 12, end: 30), expected);
    });
  });

  group('ルビ・傍点に色を付ける', () {
    test('範囲がかかれば、ひとつ丸ごと色を付ける（途中では切らない）', () {
      expect(layout(start: 2, end: 4), [
        '文:一二',
        '目印',
        '文:三*',
        'ルビ:漢字/かんじ*',
        '文:四五',
        '傍点:強調/﹅',
        '改行',
        '文:六七八。',
      ]);
      expect(layout(start: 6, end: 8), [
        '文:一二三',
        'ルビ:漢字/かんじ',
        '文:四',
        '目印',
        '文:五*',
        '傍点:強調/﹅*',
        '改行',
        '文:六七八。',
      ]);
    });

    test('範囲がルビ・傍点の中から始まるときは、その手前に目印を置く', () {
      expect(layout(start: 3, end: 5), [
        '文:一二三',
        '目印',
        'ルビ:漢字/かんじ*',
        '文:四五',
        '傍点:強調/﹅',
        '改行',
        '文:六七八。',
      ]);
      // 親文字の2文字目から始まる範囲
      expect(layout(start: 4, end: 6), [
        '文:一二三',
        '目印',
        'ルビ:漢字/かんじ*',
        '文:四*',
        '文:五',
        '傍点:強調/﹅',
        '改行',
        '文:六七八。',
      ]);
      expect(layout(start: 8, end: 9), [
        '文:一二三',
        'ルビ:漢字/かんじ',
        '文:四五',
        '目印',
        '傍点:強調/﹅*',
        '改行',
        '文:六七八。',
      ]);
    });

    test('ルビを消しているときも、親文字は丸ごと色を付ける', () {
      expect(layout(ruby: false, start: 2, end: 4), [
        '文:一二',
        '目印',
        '文:三*',
        '文:漢字*',
        '文:四五',
        '傍点:強調/﹅',
        '改行',
        '文:六七八。',
      ]);
      expect(layout(ruby: false, start: 4, end: 6), [
        '文:一二三',
        '目印',
        '文:漢字*',
        '文:四*',
        '文:五',
        '傍点:強調/﹅',
        '改行',
        '文:六七八。',
      ]);
    });
  });

  group('改行と、範囲の端', () {
    test('改行には色を付けない。範囲が改行から始まるときは、その手前に目印を置く', () {
      expect(layout(start: 9, end: 11), [
        '文:一二三',
        'ルビ:漢字/かんじ',
        '文:四五',
        '傍点:強調/﹅',
        '目印',
        '改行',
        '文:六*',
        '文:七八。',
      ]);
      expect(layout(start: 9, end: 10), [
        '文:一二三',
        'ルビ:漢字/かんじ',
        '文:四五',
        '傍点:強調/﹅',
        '目印',
        '改行',
        '文:六七八。',
      ]);
    });

    test('本文の全部にかかる範囲', () {
      expect(layout(start: 0, end: 14), [
        '目印',
        '文:一二三*',
        'ルビ:漢字/かんじ*',
        '文:四五*',
        '傍点:強調/﹅*',
        '改行',
        '文:六七八。*',
      ]);
    });

    test('本文の外の範囲なら、何も変えない', () {
      expect(layout(start: 20, end: 25), plain);
    });

    test('目印の鍵を渡さなければ、色だけ付けて目印は置かない', () {
      expect(layout(start: 3, end: 5, anchor: null), [
        '文:一二三',
        'ルビ:漢字/かんじ*',
        '文:四五',
        '傍点:強調/﹅',
        '改行',
        '文:六七八。',
      ]);
    });
  });
}
