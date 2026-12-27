import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_navigation.dart';

void main() {
  group('ReaderNavigation.move（縦書きページ送り）', () {
    Future<void> pumpPagesOf(
      WidgetTester tester,
      ReaderNavigation navigation, {
      Key? key,
    }) => tester.pumpWidget(
      MaterialApp(
        home: PageView.builder(
          key: key,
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

    testWidgets('動いている途中で本文の部品が外れても、向かっていた先は覚えている', (
      tester,
    ) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // ページの間にいるうちに、本文の部品が外れる。
      // 終わったときの位置は尋ねられないので、最後に伝わった位置で決まる
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump();
      await pumpPagesOf(tester, navigation);
      expect(navigation.pageController.page, 0);

      // 指でページの間まで動かしている最中に、1ページ送る
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-280, 0));
      await tester.pump();

      expect(next(navigation), isTrue);
      await gesture.up();
      await tester.pumpAndSettle();

      // 途中で止められたときと同じ扱いで、向かっていた先（1）から数える。
      // これまでの挙動を、そのまま固定している
      expect(navigation.pageController.page, 2);
    });

    testWidgets('本文の部品が組み直されたら、前の位置ではなく今のページから数える', (
      tester,
    ) async {
      final navigation = await pumpPages(tester);
      navigation.jumpToPage(2);
      await tester.pump();
      expect(navigation.currentPage.value, 2);

      // 外れて、初めのページから組み直される（位置が変わった知らせは来ない）
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await pumpPagesOf(tester, navigation);
      expect(navigation.pageController.page, 0);

      expect(next(navigation), isTrue);
      await tester.pumpAndSettle();

      expect(navigation.pageController.page, 1);
    });

    testWidgets('動いている途中で本文の部品が入れ替わったら、向かっていた先を忘れる', (
      tester,
    ) async {
      final navigation = await pumpPages(tester);

      expect(next(navigation), isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // 同じフレームで別の部品に入れ替わり、初めのページから組み直される
      await pumpPagesOf(tester, navigation, key: const ValueKey('rebuilt'));
      expect(navigation.pageController.page, 0);

      // 指でページの間まで動かしている最中に、1ページ送る
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-280, 0));
      await tester.pump();
      final dragged = navigation.pageController.page!;
      expect(dragged, greaterThan(0.2));
      expect(dragged, lessThan(0.5));

      expect(next(navigation), isTrue);
      await gesture.up();
      await tester.pumpAndSettle();

      // 入れ替わる前の行き先（1）を覚えたままだと、そこから数えて 2 へ行く
      expect(navigation.pageController.page, 1);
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

  group('ReaderNavigation.progress（横書きの進み具合）', () {
    testWidgets('動ける範囲（0〜900）の中での割合になる', (tester) async {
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

      navigation.horizontalController.jumpTo(225);
      expect(navigation.progress.value, 0.25);

      navigation.horizontalController.jumpTo(900);
      expect(navigation.progress.value, 1);
    });

    testWidgets('1画面に収まる（動ける範囲が無い）本文は、読み終わりとして扱う', (tester) async {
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
            child: const SizedBox(height: 300, width: 400),
          ),
        ),
      );
      expect(navigation.horizontalController.position.maxScrollExtent, 0);
      expect(navigation.progress.value, 0);

      // 位置が動いた知らせが来たとき（端を越えて引っ張ったときなど）
      navigation.horizontalController.jumpTo(10);
      expect(navigation.progress.value, 1);
      await tester.pumpAndSettle();
      expect(navigation.progress.value, 1);
    });
  });
}
