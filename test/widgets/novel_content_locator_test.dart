import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/reader_navigation.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content.dart';
import 'package:novelty/widgets/novel_content_view.dart';

/// 本文の部品が、表示の形ごとの「場所 → 本文位置」の求め方を、話ごとの窓口
/// （`ReaderNavigation.textLocator`）に登録することを確かめる。
void main() {
  const settings = AppSettings(
    isVertical: false,
    fontSize: 20,
    themeMode: ThemeMode.system,
    lineHeight: 1.5,
    isIncognito: false,
    isPageFlip: false,
    isRubyEnabled: false,
  );

  // 1行が6文字（5文字と句点）＋改行。本文位置は、行ごとに 7 ずつ進む
  final content = <NovelContentElement>[
    for (final line in ['一二三四五。', '六七八九十。', 'あいうえお。']) ...[
      NovelContentElement.plainText(line),
      NovelContentElement.newLine(),
    ],
  ];

  Future<ReaderNavigation> pumpBody(
    WidgetTester tester,
    AppSettings settings,
  ) async {
    final navigation = ReaderNavigation();
    addTearDown(navigation.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelContentBody(
            source: NovelSource.narou,
            workId: 'n1234ab',
            episode: 1,
            content: AsyncData(content),
            settings: AsyncData(settings),
            navigation: navigation,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return navigation;
  }

  group('横書き', () {
    testWidgets('たたいた文字の本文位置を、話ごとの窓口から引ける', (tester) async {
      final navigation = await pumpBody(tester, settings);
      final text = tester.getRect(find.byType(NovelContentView));
      // 文字は 20 の升目に並び、行の高さは 20 × 1.5
      Offset at(int line, int column) =>
          text.topLeft + Offset(column * 20 + 10, line * 30 + 15);

      expect(navigation.textLocator.bodyOffsetAt(at(0, 0)), 0);
      expect(navigation.textLocator.bodyOffsetAt(at(0, 3)), 3);
      expect(navigation.textLocator.bodyOffsetAt(at(1, 0)), 7);
      expect(navigation.textLocator.bodyOffsetAt(at(2, 5)), 19);
    });

    testWidgets('本文の外（上の余白）は、文字が無い', (tester) async {
      final navigation = await pumpBody(tester, settings);
      final text = tester.getRect(find.byType(NovelContentView));

      expect(
        navigation.textLocator.bodyOffsetAt(text.topLeft - const Offset(0, 4)),
        isNull,
      );
    });
  });

  testWidgets('本文の部品が外れたら、窓口は何も返さない', (tester) async {
    final navigation = await pumpBody(tester, settings);
    final text = tester.getRect(find.byType(NovelContentView));
    expect(
      navigation.textLocator.bodyOffsetAt(text.topLeft + const Offset(10, 15)),
      0,
    );

    await tester.pumpWidget(const SizedBox());

    expect(
      navigation.textLocator.bodyOffsetAt(text.topLeft + const Offset(10, 15)),
      isNull,
    );
  });
}
