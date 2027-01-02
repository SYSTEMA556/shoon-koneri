import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tategaki/tategaki.dart';

/// 縦書きのページ送り表示が、色を付けた範囲のあるページへ自分でめくることを
/// 確かめる。
///
/// 画面は幅 300・高さ 200、文字は 16。1列は幅 16 で 12 文字、1ページに 18 列
/// （216 文字）入る。600 文字なので 3 ページで、境目の要素は 216 番と 432 番。
void main() {
  const style = TextStyle(fontSize: 16);
  final elements = TategakiParser.parse(
    List.filled(60, 'あいうえおかきくけこ').join(),
  );

  late PageController controller;
  int? pageCount;

  setUp(() {
    controller = PageController();
    pageCount = null;
  });

  tearDown(() => controller.dispose());

  Future<void> pumpPaged(
    WidgetTester tester, {
    int? highlightStart,
    bool followHighlight = true,
    double width = 300,
    double height = 200,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: DefaultTextStyle(
            style: style,
            child: SizedBox(
              width: width,
              height: height,
              child: TategakiTextPaged(
                elements,
                width: width,
                height: height,
                controller: controller,
                followHighlight: followHighlight,
                preservePositionOnResize: true,
                onPageCountChanged: (count) => pageCount = count,
                highlight: highlightStart == null
                    ? null
                    : TategakiHighlight(
                        start: highlightStart,
                        end: highlightStart + 5,
                        color: Colors.yellow,
                      ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  // [page] ページ目を開いてから、範囲の先頭を [start] 番の要素に移す
  Future<void> moveHighlight(
    WidgetTester tester, {
    required int start,
    int page = 0,
    bool followHighlight = true,
  }) async {
    await tester.pumpWidget(const SizedBox());
    await pumpPaged(tester, followHighlight: followHighlight);
    await tester.pumpAndSettle();
    if (page != 0) controller.jumpToPage(page);
    await tester.pumpAndSettle();
    await pumpPaged(
      tester,
      highlightStart: start,
      followHighlight: followHighlight,
    );
  }

  // めくり終わったあとのページ
  Future<int> pageAfter(
    WidgetTester tester, {
    required int start,
    int page = 0,
    bool followHighlight = true,
  }) async {
    await moveHighlight(
      tester,
      start: start,
      page: page,
      followHighlight: followHighlight,
    );
    await tester.pumpAndSettle();
    return controller.page!.round();
  }

  testWidgets('3ページに分かれる', (tester) async {
    await pumpPaged(tester);
    await tester.pumpAndSettle();

    expect(pageCount, 3);
  });

  testWidgets('範囲の先頭が今のページにあれば、めくらない', (tester) async {
    expect(await pageAfter(tester, start: 10), 0);
    // 215 番は、1ページ目の最後の要素
    expect(await pageAfter(tester, start: 215), 0);
    expect(await pageAfter(tester, start: 216, page: 1), 1);
    expect(await pageAfter(tester, start: 431, page: 1), 1);
  });

  testWidgets('範囲の先頭がある別のページへ、めくる', (tester) async {
    // 216 番は2ページ目の最初、432 番は3ページ目の最初の要素
    expect(await pageAfter(tester, start: 216), 1);
    expect(await pageAfter(tester, start: 431), 1);
    expect(await pageAfter(tester, start: 432), 2);
    expect(await pageAfter(tester, start: 599), 2);
    expect(await pageAfter(tester, start: 100, page: 2), 0);
    expect(await pageAfter(tester, start: 300, page: 2), 1);
  });

  testWidgets('隣のページへは、めくる動きで移る', (tester) async {
    await moveHighlight(tester, start: 216);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // めくっている途中
    expect(controller.page, greaterThan(0));
    expect(controller.page, lessThan(1));
    await tester.pumpAndSettle();
    expect(controller.page, 1);
  });

  testWidgets('離れたページへは、一気に移る', (tester) async {
    await moveHighlight(tester, start: 432);
    await tester.pump();

    expect(controller.page, 2);
  });

  testWidgets('付いていかない設定なら、めくらない', (tester) async {
    expect(await pageAfter(tester, start: 432, followHighlight: false), 0);
  });

  testWidgets('高さが変わっても、開いていたページの読み始めを保つ', (tester) async {
    await pumpPaged(tester);
    await tester.pump();
    controller.jumpToPage(2);
    await tester.pump();

    // 1列が 6 文字、1ページが 108 文字になる。432 番は 5 ページ目（4）
    await pumpPaged(tester, height: 100);
    await tester.pumpAndSettle();
    expect(controller.page, 4);

    await pumpPaged(tester);
    await tester.pumpAndSettle();
    expect(controller.page, 2);
  });

  // 画面の大きさを変えても、開いていたページの最初の文字（432 番）が、
  // 変えたあとに開いているページにあることを確かめる
  Future<void> expectKeepsPlace(
    WidgetTester tester, {
    required double width,
    required double height,
    required int pageAfterResize,
  }) async {
    await pumpPaged(tester);
    await tester.pump();
    controller.jumpToPage(2);
    await tester.pump();

    await pumpPaged(tester, width: width, height: height);
    await tester.pumpAndSettle();
    expect(controller.page, pageAfterResize);

    await pumpPaged(tester);
    await tester.pumpAndSettle();
    expect(controller.page, 2);
  }

  testWidgets('幅が変わっても、開いていたページの読み始めを保つ', (tester) async {
    // 1ページの列が半分の 9 列、108 文字になる。432 番は 5 ページ目（4）
    await expectKeepsPlace(
      tester,
      width: 150,
      height: 200,
      pageAfterResize: 4,
    );
  });

  testWidgets('画面を回して幅と高さが一緒に変わっても、読み始めを保つ', (tester) async {
    // 1列が 18 文字、1ページが 8 列で 144 文字になる。432 番は 4 ページ目（3）
    await expectKeepsPlace(
      tester,
      width: 140,
      height: 300,
      pageAfterResize: 3,
    );
  });
}
