import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/utils/tategaki_converter.dart';
import 'package:tategaki/tategaki.dart';

void main() {
  group('TategakiConverter with ruby control', () {
    test('convertはisRubyEnabledがtrueのときルビを含む', () {
      final elements = <NovelContentElement>[
        PlainText('これは'),
        RubyText('テスト', 'てすと'),
        PlainText('です。'),
      ];

      final result = TategakiConverter.convert(elements);

      // RubyTextがTategakiRubyとして変換されていることを確認
      final rubyElements = result.whereType<TategakiRuby>();

      expect(rubyElements, hasLength(1));
      expect(rubyElements.first.base, equals('テスト'));
      expect(rubyElements.first.ruby, equals('てすと'));
    });

    test('convertはisRubyEnabledがfalseのときルビを除外', () {
      final elements = <NovelContentElement>[
        PlainText('これは'),
        RubyText('テスト', 'てすと'),
        PlainText('です。'),
      ];

      final result = TategakiConverter.convert(elements, isRubyEnabled: false);

      // RubyTextがPlainTextとして変換されていることを確認（TategakiRubyが存在しない）
      final rubyElements = result.whereType<TategakiRuby>();

      expect(rubyElements, hasLength(0));
    });

    test('convertはルビ設定に関わらずNewLine要素を保持する', () {
      final elements = <NovelContentElement>[
        PlainText('行1'),
        NewLine(),
        PlainText('行2'),
      ];

      final resultWithRuby = TategakiConverter.convert(elements);
      final resultWithoutRuby = TategakiConverter.convert(
        elements,
        isRubyEnabled: false,
      );

      // NewLineの数が同じことを確認
      final newLinesWithRuby = resultWithRuby.whereType<TategakiNewLine>();
      final newLinesWithoutRuby = resultWithoutRuby
          .whereType<TategakiNewLine>();

      expect(newLinesWithRuby.length, equals(newLinesWithoutRuby.length));
      expect(newLinesWithRuby.length, equals(1));
    });

    test('convertは複数のルビ要素を正しく処理する', () {
      final elements = <NovelContentElement>[
        RubyText('漢字', 'かんじ'),
        PlainText('と'),
        RubyText('平仮名', 'ひらがな'),
      ];

      // ルビ有効
      final resultWithRuby = TategakiConverter.convert(elements);
      final rubyElementsWithRuby = resultWithRuby.whereType<TategakiRuby>();
      expect(rubyElementsWithRuby, hasLength(2));

      // ルビ無効
      final resultWithoutRuby = TategakiConverter.convert(
        elements,
        isRubyEnabled: false,
      );
      final rubyElementsWithoutRuby = resultWithoutRuby
          .whereType<TategakiRuby>();
      expect(rubyElementsWithoutRuby, hasLength(0));
    });
  });

  group('TategakiConversion.bodyOffsetOf（要素の本文位置）', () {
    final conversion = TategakiConverter.convertWithOffsets([
      PlainText('あい'),
      RubyText('漢字', 'かんじ'),
      NewLine(),
      PlainText('う'),
    ]);

    test('要素の番号から、その要素が始まる本文位置を返す', () {
      expect(conversion.elements, isNotEmpty);
      for (var i = 0; i < conversion.elements.length; i++) {
        expect(conversion.bodyOffsetOf(i), conversion.offsets[i]);
      }
    });

    test('ルビは親文字の先頭、その後ろは親文字の長さぶん進む', () {
      final ruby = conversion.elements.indexWhere((e) => e is TategakiRuby);

      expect(conversion.bodyOffsetOf(ruby), 2);
      // ルビの次（改行）は 4、その次（う）は 5
      expect(conversion.bodyOffsetOf(ruby + 1), 4);
      expect(conversion.bodyOffsetOf(conversion.elements.length - 1), 5);
    });

    test('範囲の外は null', () {
      expect(conversion.bodyOffsetOf(-1), isNull);
      expect(conversion.bodyOffsetOf(conversion.elements.length), isNull);
    });
  });
}
