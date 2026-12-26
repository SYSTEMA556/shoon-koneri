import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_navigation.dart';
import 'package:novelty/reader/reader_position_bar.dart';

/// 移動の頼みを記録するだけの位置情報。
class _RecordingNavigation extends ReaderNavigation {
  final seeks = <double>[];
  final pageJumps = <int>[];

  @override
  void seek(double fraction, {required bool isVertical}) => seeks.add(fraction);

  @override
  void jumpToPage(int page) => pageJumps.add(page);
}

void main() {
  group('シークバーの上の指の動き', () {
    late _RecordingNavigation navigation;

    setUp(() => navigation = _RecordingNavigation()..progress.value = 0.2);
    tearDown(() => navigation.dispose());

    // 400x800 の画面の、下の端に位置バーを置く（端末のナビゲーションバーが無いときの置き方）
    Future<void> pumpBar(WidgetTester tester, {bool paged = false}) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      if (paged) navigation.pageCount.value = 11;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ReaderPositionBar(
                navigation: navigation,
                isVertical: paged,
                isPageFlip: paged,
                onToggleControls: () {},
              ),
            ),
          ),
        ),
      );
    }

    // シークバーの、左から fraction の所
    Offset onSlider(WidgetTester tester, double fraction) {
      final rect = tester.getRect(find.byType(Slider));
      return Offset(rect.left + rect.width * fraction, rect.center.dy);
    }

    testWidgets('タップすると、その位置へ移る', (tester) async {
      await pumpBar(tester);

      await tester.tapAt(onSlider(tester, 0.5));
      await tester.pump();

      expect(navigation.seeks, hasLength(1));
      expect(navigation.seeks.single, closeTo(0.5, 0.05));
    });

    testWidgets('横に動かして離すと、離した位置へ移る', (tester) async {
      await pumpBar(tester);

      final gesture = await tester.startGesture(onSlider(tester, 0.2));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(90, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(navigation.seeks, hasLength(1));
      expect(navigation.seeks.single, greaterThan(0.4));
    });

    testWidgets('横に動かす途中で指が上下にぶれても、離した位置へ移る', (tester) async {
      await pumpBar(tester);

      final gesture = await tester.startGesture(onSlider(tester, 0.2));
      await gesture.moveBy(const Offset(30, -8));
      await gesture.moveBy(const Offset(90, -30));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(navigation.seeks, hasLength(1));
    });

    // 端末のバーを出すスワイプ（下の端から上へ）は、シークバーの上で始まる
    testWidgets('下の端から上へ払っても、位置は動かさない', (tester) async {
      await pumpBar(tester);

      final gesture = await tester.startGesture(
        Offset(onSlider(tester, 0.7).dx, 798),
      );
      await gesture.moveBy(const Offset(2, -30));
      await gesture.moveBy(const Offset(3, -150));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(navigation.seeks, isEmpty);
      // 表示も、元の位置のまま
      expect(find.text('20%'), findsOneWidget);
    });

    testWidgets('押してしばらく置いてから上へ払っても、位置は動かさない', (tester) async {
      await pumpBar(tester);

      final gesture = await tester.startGesture(onSlider(tester, 0.7));
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.moveBy(const Offset(0, -30));
      await gesture.moveBy(const Offset(0, -150));
      await tester.pump();
      // 払っている間も、表示は元の位置のまま
      expect(find.text('20%'), findsOneWidget);
      await gesture.up();
      await tester.pump();

      expect(navigation.seeks, isEmpty);
    });

    testWidgets('端末に取り上げられた指では、位置は動かさない', (tester) async {
      await pumpBar(tester);

      final gesture = await tester.startGesture(onSlider(tester, 0.7));
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.cancel();
      await tester.pump();

      expect(navigation.seeks, isEmpty);
      expect(find.text('20%'), findsOneWidget);
    });

    testWidgets('ページ送りでも、上へ払った指ではページを移らない', (tester) async {
      await pumpBar(tester, paged: true);

      final gesture = await tester.startGesture(onSlider(tester, 0.3));
      await gesture.moveBy(const Offset(0, -30));
      await gesture.moveBy(const Offset(0, -150));
      await gesture.up();
      await tester.pump();
      expect(navigation.pageJumps, isEmpty);

      await tester.tapAt(onSlider(tester, 0.3));
      await tester.pump();
      expect(navigation.pageJumps, hasLength(1));
    });

    testWidgets('払ったあとも、次のタップは効く', (tester) async {
      await pumpBar(tester);

      final gesture = await tester.startGesture(onSlider(tester, 0.7));
      await gesture.moveBy(const Offset(0, -30));
      await gesture.moveBy(const Offset(0, -150));
      await gesture.up();
      await tester.pump();

      await tester.tapAt(onSlider(tester, 0.5));
      await tester.pump();

      expect(navigation.seeks, hasLength(1));
    });
  });

  group('seekBarTouchMoves（シークバーの上の指を、移動として扱うか）', () {
    const slop = 18.0;

    test('ほとんど動いていなければ、タップとして扱う', () {
      expect(seekBarTouchMoves(Offset.zero, slop: slop), isTrue);
      expect(seekBarTouchMoves(const Offset(3, -10), slop: slop), isTrue);
    });

    test('横の動きのほうが大きければ、ドラッグとして扱う', () {
      expect(seekBarTouchMoves(const Offset(120, -40), slop: slop), isTrue);
      expect(seekBarTouchMoves(const Offset(-60, 30), slop: slop), isTrue);
    });

    test('縦の動きのほうが大きければ、バーを横切る払いとして、扱わない', () {
      expect(seekBarTouchMoves(const Offset(5, -180), slop: slop), isFalse);
      expect(seekBarTouchMoves(const Offset(-20, 60), slop: slop), isFalse);
    });
  });

  testWidgets('本文を押さずに操作バーを開閉できる', (tester) async {
    final navigation = ReaderNavigation();
    addTearDown(navigation.dispose);
    var visible = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ReaderPositionBar(
              navigation: navigation,
              isVertical: true,
              isPageFlip: false,
              controlsVisible: visible,
              onToggleControls: () => setState(() => visible = !visible),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('読書の操作を表示'));
    await tester.pump();
    expect(visible, isTrue);
    await tester.tap(find.byTooltip('読書の操作を隠す'));
    await tester.pump();
    expect(visible, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('狭い画面と文字拡大でも位置と操作のボタンを表示する', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 480)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigation = ReaderNavigation()..progress.value = 0.42;
    addTearDown(navigation.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 480),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: ReaderPositionBar(
              navigation: navigation,
              isVertical: false,
              isPageFlip: false,
              onToggleControls: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('42%'), findsOneWidget);
    expect(find.byTooltip('読書の操作を表示'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
