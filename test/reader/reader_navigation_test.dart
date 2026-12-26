import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_navigation.dart';

void main() {
  group('ReaderNavigation.move（縦書きページ送り）', () {
    Future<void> pumpPagesOf(
      WidgetTester tester,
      ReaderNavigation navigation,
    ) => tester.pumpWidget(
      MaterialApp(
        home: PageView.builder(
          controller: navigation.pageController,
          itemCount: 5,
          itemBuilder: (_, index) => Center(child: Text('page $index')),
        ),
      ),
    );

    Future<ReaderNavigation> pumpPages(WidgetTester tester) async {
      final navigation = ReaderNavigation();
      addTearDown(navigation.dispose);
      navigation.pageCount.value = 5;
      await pumpPagesOf(tester, navigation);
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

    testWidgets('動いている途中で本文の部品が外れても、戻ったあとは今のページから数える', (
      tester,
    ) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // 話を切り替えたときなどに、本文の部品が外れる（位置が分からなくなる）
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump();
      expect(navigation.pageController.hasClients, isFalse);
      expect(next(navigation), isFalse);

      // 戻ってくると、部品は初めのページから組み直される
      await pumpPagesOf(tester, navigation);
      expect(next(navigation), isTrue);
      await tester.pumpAndSettle();

      expect(navigation.currentPage.value, 1);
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
