import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/reader/body_range.dart';
import 'package:novelty/utils/tategaki_converter.dart';

void main() {
  group('BodyRange（本文位置の範囲）', () {
    test('始めを含み、終わりを含まない', () {
      const range = BodyRange(3, 6);

      expect(
        [for (var i = 1; i <= 7; i++) range.contains(i)],
        [false, false, true, true, true, false, false],
      );
    });

    test('ほかの範囲と重なるかは、1文字でも共に含むかで決まる', () {
      const range = BodyRange(3, 6);

      // 隣り合うだけでは重ならない
      expect(range.overlaps(0, 3), isFalse);
      expect(range.overlaps(6, 9), isFalse);
      expect(range.overlaps(0, 4), isTrue);
      expect(range.overlaps(5, 9), isTrue);
      expect(range.overlaps(4, 5), isTrue);
      expect(range.overlaps(0, 9), isTrue);
    });

    test('始めと終わりが同じ（か逆）なら、空', () {
      expect(const BodyRange(3, 3).isEmpty, isTrue);
      expect(const BodyRange(4, 3).isEmpty, isTrue);
      expect(const BodyRange(3, 4).isEmpty, isFalse);
    });

    test('始めと終わりが同じなら、同じ値', () {
      expect(const BodyRange(3, 6), const BodyRange(3, 6));
      expect(const BodyRange(3, 6).hashCode, const BodyRange(3, 6).hashCode);
      expect(const BodyRange(3, 6), isNot(const BodyRange(3, 7)));
      expect(const BodyRange(3, 6), isNot(const BodyRange(2, 6)));
    });
  });

  group('BodyHighlight（色を付ける範囲と、その色）', () {
    const yellow = Color(0xFFFFEE00);

    test('範囲と色が同じなら、同じ値', () {
      expect(
        const BodyHighlight(BodyRange(3, 6), yellow),
        const BodyHighlight(BodyRange(3, 6), yellow),
      );
      expect(
        const BodyHighlight(BodyRange(3, 6), yellow).hashCode,
        const BodyHighlight(BodyRange(3, 6), yellow).hashCode,
      );
      expect(
        const BodyHighlight(BodyRange(3, 6), yellow),
        isNot(const BodyHighlight(BodyRange(3, 7), yellow)),
      );
      expect(
        const BodyHighlight(BodyRange(3, 6), yellow),
        isNot(const BodyHighlight(BodyRange(3, 6), Color(0xFF000000))),
      );
    });
  });

  group('本文位置の範囲を使う所', () {
    // 本文位置: 一二三。= 0〜3、漢字（ルビ）= 4〜5、四五。= 6〜8
    final elements = <NovelContentElement>[
      NovelContentElement.plainText('一二三。'),
      NovelContentElement.rubyText('漢字', 'かんじ'),
      NovelContentElement.plainText('四五。'),
    ];

    test('読み上げの文は、自分の範囲を答える', () {
      final document = SpeechDocument.fromElements(elements);

      expect(
        [for (final s in document.segments) s.range],
        const [
          BodyRange(0, 4),
          BodyRange(4, 9),
        ],
      );
    });

    test('縦書きの変換は、本文位置の範囲を要素の範囲に直す', () {
      // 縦書きの要素: 一・二・三・。 = 0〜3、漢字 = 4、四・五・。 = 5〜7
      final conversion = TategakiConverter.convertWithOffsets(elements);

      expect(conversion.elementRange(const BodyRange(4, 9)), (
        start: 4,
        end: 8,
      ));
      expect(conversion.elementRange(const BodyRange(0, 4)), (
        start: 0,
        end: 4,
      ));
    });
  });
}
