import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_navigation.dart';

void main() {
  group('pageTarget（ページ送りの行き先）', () {
    test('1ページ進む・戻る', () {
      expect(pageTarget(from: 2, direction: 1, pageCount: 5), 3);
      expect(pageTarget(from: 2, direction: -1, pageCount: 5), 1);
    });

    test('端では動けない', () {
      expect(pageTarget(from: 0, direction: -1, pageCount: 5), isNull);
      expect(pageTarget(from: 4, direction: 1, pageCount: 5), isNull);
    });

    test('総ページ数がまだ分からない（0）ときは、進める', () {
      expect(pageTarget(from: 0, direction: 1, pageCount: 0), 1);
      expect(pageTarget(from: 0, direction: -1, pageCount: 0), isNull);
    });
  });

  group('pageOrigin（ページ送りの起点）', () {
    test('止まっていれば、今のページ', () {
      expect(pageOrigin(page: 3, animating: false), 3);
      expect(pageOrigin(page: 2.6, animating: false), 3);
    });

    test('向かっている途中なら、向かっている先', () {
      // 0 → 1 へ動き始めた直後（まだ動いていない）
      expect(
        pageOrigin(page: 0, animating: true, headingFrom: 0, heading: 1),
        1,
      );
      // 途中で指に止められた（動きは止まっているが、間にいる）
      expect(
        pageOrigin(page: 0.25, animating: false, headingFrom: 0, heading: 1),
        1,
      );
      // 戻る向きも同じ
      expect(
        pageOrigin(page: 2.8, animating: false, headingFrom: 3, heading: 2),
        2,
      );
    });

    test('出発点に戻って止まっていれば、向かっていた先は忘れる', () {
      expect(
        pageOrigin(page: 0, animating: false, headingFrom: 0, heading: 1),
        0,
      );
    });

    test('行き先までの間にいなければ、今のページ', () {
      expect(
        pageOrigin(page: 4, animating: false, headingFrom: 0, heading: 1),
        4,
      );
    });
  });

  group('scrollTarget（スクロール表示の行き先）', () {
    test('画面の 9 割ぶん進む・戻る', () {
      expect(
        scrollTarget(
          pixels: 1000,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: 1,
        ),
        1450,
      );
      expect(
        scrollTarget(
          pixels: 1000,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: -1,
        ),
        550,
      );
    });

    test('端を越えない', () {
      expect(
        scrollTarget(
          pixels: 4800,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: 1,
        ),
        5000,
      );
      expect(
        scrollTarget(
          pixels: 100,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: -1,
        ),
        0,
      );
    });

    test('すでに端にいれば動けない', () {
      expect(
        scrollTarget(
          pixels: 5000,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: 1,
        ),
        isNull,
      );
      expect(
        scrollTarget(
          pixels: 0,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: -1,
        ),
        isNull,
      );
    });
  });

  group('ReaderNavigation.move（縦書きページ送り）', () {
    Future<ReaderNavigation> pumpPages(WidgetTester tester) async {
      final navigation = ReaderNavigation();
      addTearDown(navigation.dispose);
      navigation.pageCount.value = 5;
      await tester.pumpWidget(
        MaterialApp(
          home: PageView.builder(
            controller: navigation.pageController,
            itemCount: 5,
            itemBuilder: (_, index) => Center(child: Text('page $index')),
          ),
        ),
      );
      return navigation;
    }

    bool next(ReaderNavigation navigation) =>
        navigation.move(1, isVertical: true, isPageFlip: true);

    testWidgets('1回で1ページ進む', (tester) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      await tester.pumpAndSettle();

      expect(navigation.currentPage.value, 1);
    });

    testWidgets('動いている途中で続けて呼ぶと、呼んだ回数ぶん進む', (tester) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      await tester.pump(const Duration(milliseconds: 60));
      expect(next(navigation), isTrue);
      await tester.pump(const Duration(milliseconds: 60));
      expect(next(navigation), isTrue);
      await tester.pumpAndSettle();

      expect(navigation.currentPage.value, 3);
    });

    testWidgets('進んでいる途中で戻ると、元のページへ戻る', (tester) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        navigation.move(-1, isVertical: true, isPageFlip: true),
        isTrue,
      );
      await tester.pumpAndSettle();

      expect(navigation.currentPage.value, 0);
    });

    testWidgets('進んでいる途中で別のページへ移ったら、そこから数える', (tester) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      await tester.pump(const Duration(milliseconds: 60));
      // シークバーなどで離れたページへ移った
      navigation.jumpToPage(3);
      await tester.pump();
      expect(next(navigation), isTrue);
      await tester.pumpAndSettle();

      expect(navigation.currentPage.value, 4);
    });

    testWidgets('動いている途中を指で止められても、向かっていた先から数える', (tester) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      // 動きは最初のフレームから始まるので、始めてから 60ms 進める
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // 触れると、動きはその場で止まる（ページの間にいる）
      final gesture = await tester.startGesture(const Offset(400, 300));
      await tester.pump();
      final held = navigation.pageController.page!;
      expect(held, greaterThan(0));
      expect(held, lessThan(0.5));

      expect(next(navigation), isTrue);
      await gesture.up();
      await tester.pumpAndSettle();

      expect(navigation.currentPage.value, 2);
    });

    testWidgets('止まったあとは、今のページから数える', (tester) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      await tester.pumpAndSettle();
      expect(
        navigation.move(-1, isVertical: true, isPageFlip: true),
        isTrue,
      );
      await tester.pumpAndSettle();

      expect(navigation.currentPage.value, 0);
    });

    testWidgets('最後のページより先へは動けない', (tester) async {
      final navigation = await pumpPages(tester);
      navigation.jumpToPage(4);
      await tester.pump();

      expect(next(navigation), isFalse);
    });

    testWidgets('連打しても最後のページで止まる', (tester) async {
      final navigation = await pumpPages(tester);
      navigation.jumpToPage(3);
      await tester.pump();

      expect(next(navigation), isTrue);
      expect(next(navigation), isFalse);
      await tester.pumpAndSettle();

      expect(navigation.currentPage.value, 4);
    });
  });

  group('ReaderNavigation.move（横書き）', () {
    Future<ReaderNavigation> pumpScroll(WidgetTester tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(400, 500);
      addTearDown(tester.view.reset);
      final navigation = ReaderNavigation();
      addTearDown(navigation.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: SingleChildScrollView(
            controller: navigation.horizontalController,
            child: const SizedBox(height: 1400, width: 400),
          ),
        ),
      );
      return navigation;
    }

    bool step(ReaderNavigation navigation, int direction) =>
        navigation.move(direction, isVertical: false, isPageFlip: false);

    testWidgets('画面の 9 割ぶん進み、端で止まり、端では動けない', (tester) async {
      final navigation = await pumpScroll(tester);
      final position = navigation.horizontalController.position;

      expect(step(navigation, 1), isTrue);
      await tester.pumpAndSettle();
      expect(position.pixels, 450);

      // 残りは 450（端は 900）
      expect(step(navigation, 1), isTrue);
      await tester.pumpAndSettle();
      expect(position.pixels, 900);

      expect(step(navigation, 1), isFalse);

      expect(step(navigation, -1), isTrue);
      await tester.pumpAndSettle();
      expect(position.pixels, 450);
    });

    testWidgets('先頭では戻れない', (tester) async {
      final navigation = await pumpScroll(tester);

      expect(step(navigation, -1), isFalse);
    });
  });
}
