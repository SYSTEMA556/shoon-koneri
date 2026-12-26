import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_frame.dart';

void main() {
  const contentKey = ValueKey('content');
  const positionKey = ValueKey('position');
  const readAloudKey = ValueKey('readAloud');

  // 400x800 の画面。端末の余白は 左30・上40・右20・下24
  Future<void> pumpFrame(
    WidgetTester tester, {
    bool controlsVisible = false,
    bool readAloud = false,
    int bottomGuardPercent = 10,
    double bottomInset = 24,
    double hiddenBottomBarHeight = 0,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    final insets = FakeViewPadding(
      left: 30,
      top: 40,
      right: 20,
      bottom: bottomInset,
    );
    tester.view.padding = insets;
    tester.view.viewPadding = insets;

    await tester.pumpWidget(
      MaterialApp(
        home: ReaderFrame(
          background: Colors.white,
          controlsVisible: controlsVisible,
          controls: AppBar(title: const Text('操作バー')),
          content: const ReaderContentInsets(
            child: SizedBox.expand(key: contentKey),
          ),
          positionBar: const SizedBox(key: positionKey, height: 48),
          readAloudBar: readAloud
              ? const SizedBox(key: readAloudKey, height: 56)
              : null,
          bottomGuardPercent: bottomGuardPercent,
          hiddenBottomBarHeight: hiddenBottomBarHeight,
        ),
      ),
    );
  }

  group('ReaderFrame（読書画面の枠）', () {
    testWidgets('本文は、上と左右の端末の余白を避け、下は位置バーの上まで使う', (tester) async {
      await pumpFrame(tester);

      // 下の帯は画面の高さの 10%（80）。その上に位置バー（48）
      expect(
        tester.getRect(find.byKey(contentKey)),
        const Rect.fromLTRB(30, 40, 380, 672),
      );
    });

    testWidgets('位置バーは、左右の余白を避けて、下の帯のすぐ上に置く', (tester) async {
      await pumpFrame(tester);

      expect(
        tester.getRect(find.byKey(positionKey)),
        const Rect.fromLTRB(30, 672, 380, 720),
      );
    });

    testWidgets('下の帯は、端末の下の領域と、画面の高さの割合の大きいほうを空ける', (tester) async {
      // 割合が 0 なら、端末の下の領域（24）だけ
      await pumpFrame(tester, bottomGuardPercent: 0);
      expect(tester.getRect(find.byKey(positionKey)).bottom, 776);

      // 割合のほうが大きければ、割合（800 の 20% = 160）
      await pumpFrame(tester, bottomGuardPercent: 20);
      expect(tester.getRect(find.byKey(positionKey)).bottom, 640);
    });

    testWidgets('端末のバーを隠していて余白が 0 と届いても、下の帯は隠す前のバーの高さを空ける', (
      tester,
    ) async {
      await pumpFrame(
        tester,
        bottomGuardPercent: 0,
        bottomInset: 0,
        hiddenBottomBarHeight: 48,
      );

      expect(tester.getRect(find.byKey(positionKey)).bottom, 752);
    });

    testWidgets('端末のバーが出ている間と隠れたあとで、位置バーの場所は変わらない', (tester) async {
      await pumpFrame(tester, bottomGuardPercent: 0, bottomInset: 48);
      final shown = tester.getRect(find.byKey(positionKey));

      await pumpFrame(
        tester,
        bottomGuardPercent: 0,
        bottomInset: 0,
        hiddenBottomBarHeight: 48,
      );

      expect(tester.getRect(find.byKey(positionKey)), shown);
    });

    testWidgets('下の帯に触れても、本文には届かない', (tester) async {
      var taps = 0;
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpWidget(
        MaterialApp(
          home: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: ReaderFrame(
              background: Colors.white,
              controlsVisible: false,
              controls: AppBar(),
              content: const SizedBox.expand(),
              positionBar: const SizedBox(height: 48),
              bottomGuardPercent: 10,
            ),
          ),
        ),
      );

      await tester.tapAt(const Offset(200, 780));
      expect(taps, 0);
      await tester.tapAt(const Offset(200, 300));
      expect(taps, 1);
    });

    testWidgets('読み上げの操作は、位置バーの少し上に、左右の余白を避けて置く', (tester) async {
      await pumpFrame(tester, readAloud: true);

      expect(
        tester.getRect(find.byKey(readAloudKey)),
        const Rect.fromLTRB(30 + 16, 672 - 8 - 56, 380 - 16, 672 - 8),
      );
    });

    testWidgets('読み上げの操作が無ければ、置かない', (tester) async {
      await pumpFrame(tester);

      expect(find.byKey(readAloudKey), findsNothing);
    });

    testWidgets('操作バーは、出すと決めている間だけ、画面の上の端から出す', (tester) async {
      await pumpFrame(tester);
      expect(find.byType(AppBar), findsNothing);

      await pumpFrame(tester, controlsVisible: true);
      // 端末の上の余白（40）を含めた高さを取り、題はその下に出す
      expect(
        tester.getRect(find.byType(AppBar)),
        const Rect.fromLTRB(0, 0, 400, 40 + kToolbarHeight),
      );
      expect(tester.getRect(find.text('操作バー')).top, greaterThan(40));
    });

    testWidgets('操作バーを出しても、本文の枠は動かない（本文の上に重ねる）', (tester) async {
      await pumpFrame(tester);
      final hidden = tester.getRect(find.byKey(contentKey));

      await pumpFrame(tester, controlsVisible: true);

      expect(tester.getRect(find.byKey(contentKey)), hidden);
      expect(
        tester.getRect(find.byKey(positionKey)),
        const Rect.fromLTRB(30, 672, 380, 720),
      );
    });

    testWidgets('操作バーの上のタップは、下の本文には届かない', (tester) async {
      var taps = 0;
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderFrame(
            background: Colors.white,
            controlsVisible: true,
            controls: AppBar(title: const Text('操作バー')),
            content: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox.expand(),
            ),
            positionBar: const SizedBox(height: 48),
            bottomGuardPercent: 10,
          ),
        ),
      );

      await tester.tapAt(const Offset(200, 30));
      expect(taps, 0);
      await tester.tapAt(const Offset(200, 300));
      expect(taps, 1);
    });
  });
}
