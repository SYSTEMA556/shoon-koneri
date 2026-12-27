import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/reader_navigation.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content.dart';
import 'package:novelty/widgets/novel_content_view.dart';
import 'package:tategaki/tategaki.dart';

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

  /// [points] を順にたたいて、返ってきた本文位置を、続けて同じものを1つに
  /// まとめて並べる（文字の大きさを決め打ちせずに、並び順を確かめる）。
  List<int?> sweep(ReaderNavigation navigation, Iterable<Offset> points) {
    final found = <int?>[];
    for (final point in points) {
      final offset = navigation.textLocator.bodyOffsetAt(point);
      if (found.isEmpty || found.last != offset) found.add(offset);
    }
    return found;
  }

  for (final isPageFlip in [false, true]) {
    final vertical = settings.copyWith(
      isVertical: true,
      isPageFlip: isPageFlip,
    );
    // 本文を描いている部品（どちらの表示でも、本文はこの枠の中）
    final body = isPageFlip
        ? find.byType(TategakiTextPaged)
        : find.byType(TategakiText);

    group(isPageFlip ? '縦書き（ページ送り）' : '縦書き（スクロール）', () {
      testWidgets('右の列から順に、行の先頭の本文位置が並ぶ', (tester) async {
        final navigation = await pumpBody(tester, vertical);
        final rect = tester.getRect(body);

        // 1文字目の高さを、右から左へなぞる（行ごとに列が変わる）
        final found = sweep(navigation, [
          for (var x = rect.right - 1; x > rect.left; x -= 2)
            Offset(x, rect.top + 10),
        ]);

        expect(found.whereType<int>(), [0, 7, 14]);
      });

      testWidgets('列の中は、上から順に本文位置が進む', (tester) async {
        final navigation = await pumpBody(tester, vertical);
        final rect = tester.getRect(body);
        // 1列目（いちばん右の列）のある横位置を探す
        final x =
            [
              for (var x = rect.right - 1; x > rect.left; x -= 2) x,
            ].firstWhere(
              (x) =>
                  navigation.textLocator.bodyOffsetAt(
                    Offset(x, rect.top + 10),
                  ) ==
                  0,
            );

        final found = sweep(navigation, [
          for (var y = rect.top; y < rect.bottom; y += 4) Offset(x + -4, y),
        ]);

        // 「一二三四五。」の6文字。下の空きは、列の最後の文字
        expect(found, [0, 1, 2, 3, 4, 5]);
      });
    });
  }

  testWidgets('縦書きでは、ルビの後ろの文字も本文位置がずれない', (tester) async {
    final navigation = ReaderNavigation();
    addTearDown(navigation.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelContentBody(
            source: NovelSource.narou,
            workId: 'n1234ab',
            episode: 1,
            content: AsyncData([
              NovelContentElement.plainText('あい'),
              NovelContentElement.rubyText('漢字', 'かんじ'),
              NovelContentElement.plainText('うえ'),
            ]),
            settings: AsyncData(
              settings.copyWith(isVertical: true, isRubyEnabled: true),
            ),
            navigation: navigation,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byType(TategakiText));
    final x =
        [
          for (var x = rect.right - 1; x > rect.left; x -= 2) x,
        ].firstWhere(
          (x) =>
              navigation.textLocator.bodyOffsetAt(Offset(x, rect.top + 4)) == 0,
        );

    final found = sweep(navigation, [
      for (var y = rect.top; y < rect.bottom; y += 4) Offset(x - 4, y),
    ]);

    // あ い [漢字] う え（ルビは親文字2文字ぶん）
    expect(found, [0, 1, 2, 4, 5]);
  });

  testWidgets('表示の形を切り替えたら、新しい形の求め方に替わる', (tester) async {
    final navigation = await pumpBody(tester, settings);
    final text = tester.getRect(find.byType(NovelContentView));
    expect(
      navigation.textLocator.bodyOffsetAt(text.topLeft + const Offset(10, 15)),
      0,
    );

    // 横書き → 縦書き
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelContentBody(
            source: NovelSource.narou,
            workId: 'n1234ab',
            episode: 1,
            content: AsyncData(content),
            settings: AsyncData(settings.copyWith(isVertical: true)),
            navigation: navigation,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byType(TategakiText));

    expect(navigation.textLocator.isAttached, isTrue);
    expect(
      sweep(navigation, [
        for (var x = rect.right - 1; x > rect.left; x -= 2)
          Offset(x, rect.top + 10),
      ]).whereType<int>(),
      [0, 7, 14],
    );

    // 縦書き → 横書き
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelContentBody(
            source: NovelSource.narou,
            workId: 'n1234ab',
            episode: 1,
            content: AsyncData(content),
            settings: const AsyncData(settings),
            navigation: navigation,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final again = tester.getRect(find.byType(NovelContentView));

    expect(
      navigation.textLocator.bodyOffsetAt(again.topLeft + const Offset(10, 45)),
      7,
    );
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
    expect(navigation.textLocator.isAttached, isFalse);
  });

  testWidgets('縦書きの本文の部品が外れても、窓口は何も返さない', (tester) async {
    final navigation = await pumpBody(
      tester,
      settings.copyWith(isVertical: true),
    );
    expect(navigation.textLocator.isAttached, isTrue);

    await tester.pumpWidget(const SizedBox());

    expect(navigation.textLocator.isAttached, isFalse);
  });
}
