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

/// 本文の部品が、表示の形ごとに決める長さ（まわりの余白・1行の長さの上限・
/// 色を付ける範囲）を確かめる。
void main() {
  const horizontal = AppSettings(
    isVertical: false,
    fontSize: 20,
    themeMode: ThemeMode.system,
    lineHeight: 1.5,
    isIncognito: false,
    isPageFlip: false,
    isRubyEnabled: true,
  );
  final verticalScroll = horizontal.copyWith(isVertical: true);
  final verticalPaged = horizontal.copyWith(isVertical: true, isPageFlip: true);

  // 本文位置: 一二三 = 0〜2、漢字（ルビ）= 3〜4、四五。= 5〜7、改行 = 8。
  // 縦書きの要素: 一・二・三 = 0〜2、漢字 = 3、四・五・。 = 4〜6、改行 = 7
  final content = <NovelContentElement>[
    NovelContentElement.plainText('一二三'),
    NovelContentElement.rubyText('漢字', 'かんじ'),
    NovelContentElement.plainText('四五。'),
    NovelContentElement.newLine(),
    for (var i = 0; i < 40; i++) ...[
      NovelContentElement.plainText('春の図書室で新しい本を読んでいた。'),
      NovelContentElement.newLine(),
    ],
  ];

  // 画面は 400×800。端末の操作の領域（戻る・ホーム）を [gestures] に置く
  Future<void> pumpBody(
    WidgetTester tester,
    AppSettings settings, {
    EdgeInsets gestures = EdgeInsets.zero,
    int? highlightStart,
    int? highlightEnd,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    final navigation = ReaderNavigation();
    addTearDown(navigation.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(systemGestureInsets: gestures),
            child: Scaffold(
              body: NovelContentBody(
                source: NovelSource.narou,
                workId: 'n1234ab',
                episode: 1,
                content: AsyncData(content),
                settings: AsyncData(settings),
                navigation: navigation,
                highlightStart: highlightStart,
                highlightEnd: highlightEnd,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const narrow = EdgeInsets.fromLTRB(10, 0, 8, 12);
  const wide = EdgeInsets.fromLTRB(40, 0, 24, 48);

  group('縦書きスクロール', () {
    testWidgets('左右は端末の戻る操作の領域を避け（狭ければ 16）、上下は 16', (tester) async {
      await pumpBody(tester, verticalScroll, gestures: wide);
      expect(
        tester.getRect(find.byType(TategakiText)),
        const Rect.fromLTRB(40, 16, 400 - 24, 800 - 16),
      );

      await pumpBody(tester, verticalScroll, gestures: narrow);
      expect(
        tester.getRect(find.byType(TategakiText)),
        const Rect.fromLTRB(16, 16, 400 - 16, 800 - 16),
      );
    });

    testWidgets('列の高さは、1行の文字数の上限までに抑える', (tester) async {
      // 20 文字 × 20 + 1 = 401（部品は使える高さいっぱいを取り、列を上に詰めて描く）
      await pumpBody(tester, verticalScroll.copyWith(maxLineChars: 20));
      expect(
        tester.widget<TategakiText>(find.byType(TategakiText)).height,
        401,
      );
    });

    testWidgets('色を付ける範囲を、縦書きの要素の範囲に直して渡す', (tester) async {
      await pumpBody(
        tester,
        verticalScroll,
        highlightStart: 3,
        highlightEnd: 8,
      );

      final highlight = tester
          .widget<TategakiText>(find.byType(TategakiText))
          .highlight;
      expect(highlight?.start, 3);
      expect(highlight?.end, 7);
      expect(
        highlight?.color,
        Theme.of(
          tester.element(find.byType(TategakiText)),
        ).colorScheme.primaryContainer.withValues(alpha: 0.6),
      );
    });

    testWidgets('色を付ける範囲が無ければ、渡さない', (tester) async {
      await pumpBody(tester, verticalScroll);

      expect(
        tester.widget<TategakiText>(find.byType(TategakiText)).highlight,
        isNull,
      );
    });
  });

  group('縦書きページ送り', () {
    TategakiTextPaged paged(WidgetTester tester) =>
        tester.widget<TategakiTextPaged>(find.byType(TategakiTextPaged));

    testWidgets('余白は縦書きスクロールと同じ。ページは画面いっぱいに取る', (tester) async {
      await pumpBody(tester, verticalPaged, gestures: wide);

      expect(paged(tester).padding, const EdgeInsets.fromLTRB(40, 16, 24, 16));
      expect(
        tester.getRect(find.byType(TategakiTextPaged)),
        const Rect.fromLTRB(0, 0, 400, 800),
      );

      await pumpBody(tester, verticalPaged, gestures: narrow);
      expect(paged(tester).padding, const EdgeInsets.all(16));
    });

    testWidgets('列の高さの上限を超えるぶんは、下の余白に回す', (tester) async {
      // 使える高さは 800 - 32 = 768、上限は 401。余りの 367 を下に足す
      await pumpBody(tester, verticalPaged.copyWith(maxLineChars: 20));

      expect(
        paged(tester).padding,
        const EdgeInsets.fromLTRB(16, 16, 16, 16 + 367),
      );
    });

    testWidgets('色を付ける範囲を、縦書きの要素の範囲に直して渡す', (tester) async {
      await pumpBody(
        tester,
        verticalPaged,
        highlightStart: 0,
        highlightEnd: 5,
      );

      expect(paged(tester).highlight?.start, 0);
      expect(paged(tester).highlight?.end, 4);
    });
  });

  group('横書き', () {
    EdgeInsetsGeometry? scrollPadding(WidgetTester tester) => tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .padding;

    testWidgets('左右は 16、下は端末のホーム操作の領域を避ける（狭ければ 16）', (tester) async {
      await pumpBody(tester, horizontal, gestures: wide);
      expect(
        scrollPadding(tester),
        const EdgeInsets.only(left: 16, right: 16, bottom: 48),
      );
      expect(tester.getRect(find.byType(NovelContentView)).left, 16);
      expect(tester.getRect(find.byType(NovelContentView)).right, 400 - 16);

      await pumpBody(tester, horizontal, gestures: narrow);
      expect(
        scrollPadding(tester),
        const EdgeInsets.only(left: 16, right: 16, bottom: 16),
      );
    });

    testWidgets('行の幅は、1行の文字数の上限までに抑えて、中央に置く', (tester) async {
      // 10 文字 × 20 + 1 = 201
      await pumpBody(tester, horizontal.copyWith(maxLineChars: 10));

      final text = tester.getRect(find.byType(NovelContentView));
      expect(text.width, 201);
      expect(text.center.dx, 200);
    });

    testWidgets('色を付ける範囲を、そのまま本文に渡す', (tester) async {
      await pumpBody(tester, horizontal, highlightStart: 3, highlightEnd: 8);

      final view = tester.widget<NovelContentView>(
        find.byType(NovelContentView),
      );
      expect(view.highlightStart, 3);
      expect(view.highlightEnd, 8);
      expect(
        view.highlightColor,
        Theme.of(
          tester.element(find.byType(NovelContentView)),
        ).colorScheme.primaryContainer.withValues(alpha: 0.6),
      );
    });
  });
}
