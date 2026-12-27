import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tategaki/tategaki.dart';

/// 縦書きのスクロール表示が、自分で動く所（画面1枚ぶん動く・要素へ移る・
/// 色を付けた範囲に付いていく）と、今見えている要素の知らせを確かめる。
///
/// 画面は幅 300・高さ 200、文字は 16。1列は幅 16 で 12 文字、全部で 50 列
/// （幅 800）なので、動ける範囲は 0〜500。第 c 列は 16c から始まり、最初の
/// 要素は 12c 番。
void main() {
  const style = TextStyle(fontSize: 16);
  final elements = TategakiParser.parse(
    List.filled(60, 'あいうえおかきくけこ').join(),
  );

  late TategakiTextController controller;
  late List<int> seen;

  setUp(() {
    controller = TategakiTextController();
    seen = [];
  });

  tearDown(() => controller.dispose());

  Future<void> pumpText(
    WidgetTester tester, {
    TategakiHighlight? highlight,
    bool followHighlight = true,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            height: 200,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: DefaultTextStyle(
                style: style,
                child: TategakiText(
                  elements,
                  height: 200,
                  controller: controller,
                  highlight: highlight,
                  followHighlight: followHighlight,
                  onVisibleElementChanged: seen.add,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  ScrollPosition positionOf(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable)).position;

  // 予約した動き（次の描画のあとに動かす）まで流し切る
  Future<void> settle(WidgetTester tester) async {
    tester.binding.scheduleFrame();
    await tester.pumpAndSettle();
  }

  // [from] まで動かしてから始める
  Future<ScrollPosition> pumpAt(WidgetTester tester, double from) async {
    await pumpText(tester);
    await settle(tester);
    final position = positionOf(tester);
    if (from != 0) position.jumpTo(from);
    await settle(tester);
    seen.clear();
    return position;
  }

  TategakiHighlight from(int start) =>
      TategakiHighlight(start: start, end: start + 5, color: Colors.yellow);

  group('画面1枚ぶん動く', () {
    testWidgets('画面の 9 割ぶん進み、終わりで止まる。終わりでは動けない', (tester) async {
      final position = await pumpAt(tester, 0);

      expect(controller.scrollByPage(1), isTrue);
      await settle(tester);
      expect(position.pixels, 270);

      expect(controller.scrollByPage(1), isTrue);
      await settle(tester);
      expect(position.pixels, 500);

      expect(controller.scrollByPage(1), isFalse);
    });

    testWidgets('同じだけ戻り、先頭で止まる。先頭では動けない', (tester) async {
      final position = await pumpAt(tester, 500);

      expect(controller.scrollByPage(-1), isTrue);
      await settle(tester);
      expect(position.pixels, 230);

      expect(controller.scrollByPage(-1), isTrue);
      await settle(tester);
      expect(position.pixels, 0);

      expect(controller.scrollByPage(-1), isFalse);
    });

    testWidgets('残りが 1 に満たなければ、動けないと答える', (tester) async {
      await pumpAt(tester, 499.5);
      expect(controller.scrollByPage(1), isFalse);

      await pumpAt(tester, 498.5);
      expect(controller.scrollByPage(1), isTrue);
      await settle(tester);
    });
  });

  group('今見えている最初の要素の知らせ', () {
    testWidgets('最初の表示で、先頭の要素を知らせる', (tester) async {
      await pumpText(tester);
      await settle(tester);

      expect(seen, [0]);
    });

    testWidgets('止まったとき、読み始めの端にかかっている列の最初の要素を知らせる', (tester) async {
      final position = await pumpAt(tester, 0);

      // 100 は第6列（96〜112）の中
      position.jumpTo(100);
      await settle(tester);
      expect(seen.last, 72);

      // 111.5 も、まだ第6列
      position.jumpTo(111.5);
      await settle(tester);
      expect(seen.last, 72);
    });

    testWidgets('列の境目ちょうどなら、次の列を答える', (tester) async {
      final position = await pumpAt(tester, 0);

      // 96 は、第5列の終わり＝第6列の始まり
      position.jumpTo(96);
      await settle(tester);

      expect(seen.last, 72);
    });
  });

  group('要素へ移る（シークバーなど）', () {
    testWidgets('その要素を含む列を、読み始めの端に置き、知らせる', (tester) async {
      final position = await pumpAt(tester, 0);

      // 305 番は第25列（400〜416）の中
      controller.jumpToElement(305);
      await settle(tester);

      expect(position.pixels, 400);
      expect(seen.last, 300);
    });

    testWidgets('すでに見えている列でも、読み始めの端に置く', (tester) async {
      final position = await pumpAt(tester, 0);

      // 24 番は第2列（32〜48）。画面の中にある
      controller.jumpToElement(24);
      await settle(tester);

      expect(position.pixels, 32);
    });

    testWidgets('終わりの近くなら、動ける所まで', (tester) async {
      final position = await pumpAt(tester, 0);

      // 599 番は第49列（784〜800）
      controller.jumpToElement(599);
      await settle(tester);

      expect(position.pixels, 500);
      // 500 は第31列（496〜512）の中。動ける範囲の外（784）へいったん出て、
      // そこの要素（588 番）を知らせたりはしない
      expect(seen.toSet(), {372});
    });
  });

  group('色を付けた範囲に付いていく', () {
    // 範囲の先頭を [start] 番の要素に移したあとの、スクロール位置
    Future<double> offsetAfter(
      WidgetTester tester, {
      required int start,
      double at = 0,
      bool followHighlight = true,
    }) async {
      await tester.pumpWidget(const SizedBox());
      final position = await pumpAt(tester, at);
      await pumpText(
        tester,
        highlight: from(start),
        followHighlight: followHighlight,
      );
      await settle(tester);
      return position.pixels;
    }

    testWidgets('列がまるごと見えていれば、動かさない', (tester) async {
      // 第2列（32〜48）、第17列（272〜288）は、0〜300 の中
      expect(await offsetAfter(tester, start: 24), 0);
      expect(await offsetAfter(tester, start: 204), 0);
      // 第25列（400〜416）は、400〜700 の中
      expect(await offsetAfter(tester, start: 300, at: 400), 400);
    });

    testWidgets('列が先にあれば、読み始めの端から画面の1割ぶん内側に置く', (tester) async {
      // 第18列（288〜304）は、0〜300 から少しはみ出す。行き先は 288 - 30
      expect(await offsetAfter(tester, start: 216), 258);
      // 第30列（480〜496）。行き先は 480 - 30
      expect(await offsetAfter(tester, start: 360), 450);
    });

    testWidgets('列が手前にあれば、同じ所に置くよう戻す', (tester) async {
      // 第10列（160〜176）。行き先は 160 - 30
      expect(await offsetAfter(tester, start: 120, at: 400), 130);
      // 第24列（384〜400）は、400 より手前。行き先は 384 - 30
      expect(await offsetAfter(tester, start: 288, at: 400), 354);
    });

    testWidgets('行き先は、動ける範囲（0〜500）に収める', (tester) async {
      // 第1列（16〜32）。16 - 30 は 0 より手前
      expect(await offsetAfter(tester, start: 12, at: 400), 0);
      // 第49列（784〜800）。784 - 30 は 500 より先
      expect(await offsetAfter(tester, start: 588), 500);
    });

    testWidgets('付いていかない設定なら、動かさない', (tester) async {
      expect(
        await offsetAfter(tester, start: 360, followHighlight: false),
        0,
      );
    });
  });
}
