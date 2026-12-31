import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_frame.dart';

void main() {
  const contentKey = ValueKey('content');
  const positionKey = ValueKey('position');
  const readAloudKey = ValueKey('readAloud');

  // 端末のバーが出ているとき（状態バー 24・ナビゲーションバー 48）と、隠れているとき
  const barsShown = FakeViewPadding(top: 24, bottom: 48);
  const barsHidden = FakeViewPadding.zero;

  // 本文が枠から受け取った、操作バーが重なる高さ
  late double overlap;

  // 400x800 の画面に枠を出す。同じ枠のまま、端末から届く余白や表示を変えられる
  Future<void> pumpFrame(
    WidgetTester tester, {
    FakeViewPadding insets = barsHidden,
    Size size = const Size(400, 800),
    bool controlsVisible = false,
    bool readAloud = false,
    bool fitsContent = false,
    VoidCallback? onContentTap,
    VoidCallback? onPositionTap,
    // 出し入れの動きが終わるまで進めるか
    bool settle = true,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.padding = insets;
    tester.view.viewPadding = insets;

    await tester.pumpWidget(
      MaterialApp(
        home: ReaderFrame(
          background: Colors.white,
          controlsVisible: controlsVisible,
          controls: AppBar(title: const Text('操作バー')),
          content: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onContentTap,
            child: ReaderContentInsets(
              child: Builder(
                builder: (context) {
                  overlap = ReaderOverlap.topOf(context);
                  return const SizedBox.expand(key: contentKey);
                },
              ),
            ),
          ),
          positionBar: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPositionTap,
            child: const SizedBox(key: positionKey, height: 48),
          ),
          readAloudBar: readAloud
              ? const SizedBox(key: readAloudKey, height: 56)
              : null,
          positionBarHeight: 48,
          readAloudBarHeight: 56,
          fitsContent: fitsContent,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  Rect contentRect(WidgetTester tester) =>
      tester.getRect(find.byKey(contentKey));

  group('読んでいる間（操作バーを出していない）', () {
    testWidgets('本文が画面いっぱいを使い、位置バーも操作バーも出さない', (tester) async {
      await pumpFrame(tester);

      expect(contentRect(tester), const Rect.fromLTRB(0, 0, 400, 800));
      expect(find.byKey(positionKey), findsNothing);
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('本文は、端末のバーが隠れていても届く余白（欠き込みなど）だけを避ける', (tester) async {
      await pumpFrame(
        tester,
        insets: const FakeViewPadding(left: 30, top: 40, right: 20),
      );

      expect(contentRect(tester), const Rect.fromLTRB(30, 40, 380, 800));
    });

    testWidgets('読み始めに端末のバーが出ていても、隠れたら本文が広がる', (tester) async {
      await pumpFrame(tester, insets: barsShown);
      expect(contentRect(tester), const Rect.fromLTRB(0, 24, 400, 752));

      await pumpFrame(tester);

      expect(contentRect(tester), const Rect.fromLTRB(0, 0, 400, 800));
    });

    testWidgets('画面の下の端のタップも、本文に届く', (tester) async {
      var taps = 0;
      await pumpFrame(tester, onContentTap: () => taps++);

      await tester.tapAt(const Offset(200, 795));

      expect(taps, 1);
    });

    testWidgets('読み上げの操作は、下の端の少し上に置く', (tester) async {
      await pumpFrame(tester, readAloud: true);

      expect(
        tester.getRect(find.byKey(readAloudKey)),
        const Rect.fromLTRB(16, 800 - 8 - 56, 400 - 16, 800 - 8),
      );
    });

    testWidgets('読み上げ中は、本文を帯の上で終わらせ、終えたら元に戻す', (tester) async {
      await pumpFrame(tester, readAloud: true);
      expect(
        contentRect(tester).bottom,
        tester.getRect(find.byKey(readAloudKey)).top - 8,
      );

      // 操作バーを出しても、本文の枠は動かない
      final reading = contentRect(tester);
      await pumpFrame(tester, readAloud: true, controlsVisible: true);
      expect(contentRect(tester), reading);

      await pumpFrame(tester);
      expect(contentRect(tester).bottom, 800);
    });

    testWidgets('読み上げの操作が無ければ、置かない', (tester) async {
      await pumpFrame(tester);

      expect(find.byKey(readAloudKey), findsNothing);
    });
  });

  group('操作バーを出している間', () {
    testWidgets('端末のバーが出てきても、本文の枠は動かない', (tester) async {
      await pumpFrame(tester);
      final reading = contentRect(tester);

      // 操作バーを出すと、端末のバーも出てきて、余白が届く
      await pumpFrame(tester, controlsVisible: true);
      expect(contentRect(tester), reading);
      await pumpFrame(tester, controlsVisible: true, insets: barsShown);
      expect(contentRect(tester), reading);

      // 操作バーを隠す。端末のバーが隠れきる前も、隠れたあとも動かない
      await pumpFrame(tester, insets: barsShown);
      expect(contentRect(tester), reading);
      await pumpFrame(tester);
      expect(contentRect(tester), reading);
    });

    testWidgets('操作バーは、画面の上の端から、端末の状態バーのぶんを空けて出す', (tester) async {
      await pumpFrame(tester, controlsVisible: true, insets: barsShown);

      expect(
        tester.getRect(find.byType(AppBar)),
        const Rect.fromLTRB(0, 0, 400, 24 + kToolbarHeight),
      );
      expect(tester.getRect(find.text('操作バー')).top, greaterThan(24));
    });

    testWidgets('位置バーは、端末のナビゲーションバーのすぐ上に置く', (tester) async {
      await pumpFrame(tester, controlsVisible: true, insets: barsShown);

      expect(
        tester.getRect(find.byKey(positionKey)),
        const Rect.fromLTRB(0, 800 - 48 - 48, 400, 800 - 48),
      );
    });

    testWidgets('端末のバーが出てくる前から、出たあとの場所に置いておく', (tester) async {
      // 読み始めに、端末のバーが出ていたときの余白を覚えている
      await pumpFrame(tester, insets: barsShown);
      await pumpFrame(tester);

      // 操作バーを出した直後。端末のバーはまだ出ておらず、余白は届いていない
      await pumpFrame(tester, controlsVisible: true);

      expect(tester.getRect(find.byKey(positionKey)).bottom, 800 - 48);
      expect(tester.getRect(find.byType(AppBar)).bottom, 24 + kToolbarHeight);
    });

    testWidgets('位置バーも操作バーも、端末の左右の余白を避ける', (tester) async {
      await pumpFrame(
        tester,
        controlsVisible: true,
        insets: const FakeViewPadding(left: 30, right: 20),
      );

      final bar = tester.getRect(find.byKey(positionKey));
      expect(bar.left, 30);
      expect(bar.right, 380);
    });

    testWidgets('読み上げの操作は、位置バーの少し上に置く', (tester) async {
      await pumpFrame(
        tester,
        controlsVisible: true,
        readAloud: true,
        insets: barsShown,
      );

      final bar = tester.getRect(find.byKey(positionKey));
      expect(
        tester.getRect(find.byKey(readAloudKey)),
        Rect.fromLTRB(16, bar.top - 8 - 56, 400 - 16, bar.top - 8),
      );
    });

    testWidgets('操作バーと位置バーの上のタップは、下の本文には届かない', (tester) async {
      var taps = 0;
      await pumpFrame(
        tester,
        controlsVisible: true,
        insets: barsShown,
        onContentTap: () => taps++,
      );

      await tester.tapAt(const Offset(200, 40));
      await tester.tapAt(const Offset(200, 730));
      // 端末のナビゲーションバーの下（位置バーの地の部分）
      await tester.tapAt(const Offset(200, 790));
      expect(taps, 0);

      await tester.tapAt(const Offset(200, 400));
      expect(taps, 1);
    });
  });

  group('操作バーが本文に重なる高さ（本文の先頭の余白に使う）', () {
    testWidgets('本文の上の端から、操作バーの下の端までの高さを、本文へ知らせる', (tester) async {
      await pumpFrame(tester, insets: barsShown);
      await pumpFrame(tester);
      expect(overlap, 24 + kToolbarHeight);

      await pumpFrame(tester, controlsVisible: true, insets: barsShown);
      expect(
        contentRect(tester).top + overlap,
        tester.getRect(find.byType(AppBar)).bottom,
      );
    });

    testWidgets('開いた直後（端末のバーが出ている間）から、隠れたあとまで、本文の先頭の位置は同じ', (tester) async {
      // 本文の上の端 ＋ 先頭に入れる余白
      double firstLine() => contentRect(tester).top + overlap;

      await pumpFrame(tester, insets: barsShown);
      expect(firstLine(), 24 + kToolbarHeight);

      await pumpFrame(tester);
      expect(firstLine(), 24 + kToolbarHeight);
    });

    testWidgets('枠の外では 0', (tester) async {
      late double outside;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            outside = ReaderOverlap.topOf(context);
            return const SizedBox();
          },
        ),
      );

      expect(outside, 0);
    });
  });

  group('出し入れの動き', () {
    // 出きったときの位置バーの場所（ナビゲーションバー 48 のすぐ上）
    const shownBar = Rect.fromLTRB(0, 800 - 48 - 48, 400, 800 - 48);
    const shownControlsBottom = 24 + kToolbarHeight;

    // 端末のバーが出ていたときの余白を覚えさせてから、読んでいる状態にする
    Future<void> pumpReading(
      WidgetTester tester, {
      bool readAloud = false,
    }) async {
      await pumpFrame(tester, insets: barsShown, readAloud: readAloud);
      await pumpFrame(tester, readAloud: readAloud);
    }

    // 動きを始めてから [elapsed] だけ進める
    Future<void> advance(WidgetTester tester, Duration elapsed) async {
      await tester.pump();
      await tester.pump(elapsed);
    }

    testWidgets('位置バーは、下の端の外から滑り出てくる。その間、本文は動かない', (tester) async {
      await pumpReading(tester);
      final reading = contentRect(tester);

      await pumpFrame(tester, controlsVisible: true, settle: false);
      // 出始めは、まだ画面の下の端の外にある
      expect(tester.getRect(find.byKey(positionKey)).top, 800);

      await advance(tester, const Duration(milliseconds: 100));
      final rising = tester.getRect(find.byKey(positionKey));
      expect(rising.top, lessThan(800));
      expect(rising.top, greaterThan(shownBar.top));
      expect(contentRect(tester), reading);

      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(positionKey)), shownBar);
      expect(contentRect(tester), reading);
    });

    testWidgets('位置バーは、下の端へ滑って消え、消えきったら外す', (tester) async {
      await pumpFrame(tester, controlsVisible: true, insets: barsShown);
      expect(tester.getRect(find.byKey(positionKey)), shownBar);

      await pumpFrame(tester, insets: barsShown, settle: false);
      await advance(tester, const Duration(milliseconds: 150));
      final leaving = tester.getRect(find.byKey(positionKey));
      expect(leaving.top, greaterThan(shownBar.top));
      expect(leaving.top, lessThan(800));

      await tester.pumpAndSettle();
      expect(find.byKey(positionKey), findsNothing);
    });

    testWidgets('操作バーは、上の端の外から滑り出てきて、上の端へ滑って消える', (tester) async {
      await pumpReading(tester);

      await pumpFrame(tester, controlsVisible: true, settle: false);
      expect(tester.getRect(find.byType(AppBar)).bottom, 0);

      await advance(tester, const Duration(milliseconds: 100));
      final falling = tester.getRect(find.byType(AppBar)).bottom;
      expect(falling, greaterThan(0));
      expect(falling, lessThan(shownControlsBottom));

      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(AppBar)).bottom, shownControlsBottom);

      await pumpFrame(tester, settle: false);
      await advance(tester, const Duration(milliseconds: 150));
      final rising = tester.getRect(find.byType(AppBar)).bottom;
      expect(rising, greaterThan(0));
      expect(rising, lessThan(shownControlsBottom));

      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('消えていく途中で出し直すと、その場所から出てくる', (tester) async {
      await pumpFrame(tester, controlsVisible: true, insets: barsShown);

      await pumpFrame(tester, insets: barsShown, settle: false);
      await advance(tester, const Duration(milliseconds: 150));
      final leaving = tester.getRect(find.byKey(positionKey)).top;

      await pumpFrame(
        tester,
        controlsVisible: true,
        insets: barsShown,
        settle: false,
      );
      // 下の端まで戻らず、消えかけていた場所から続ける
      expect(tester.getRect(find.byKey(positionKey)).top, leaving);

      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(positionKey)), shownBar);
    });

    testWidgets('消えていく位置バーは、触っても反応せず、下の本文にも届かない', (tester) async {
      var contentTaps = 0;
      var positionTaps = 0;
      Future<void> pump({required bool visible, bool settle = true}) =>
          pumpFrame(
            tester,
            controlsVisible: visible,
            insets: barsShown,
            settle: settle,
            onContentTap: () => contentTaps++,
            onPositionTap: () => positionTaps++,
          );

      // 出ている間は、触れる
      await pump(visible: true);
      await tester.tapAt(shownBar.center);
      expect(positionTaps, 1);

      await pump(visible: false, settle: false);
      await advance(tester, const Duration(milliseconds: 150));
      final leaving = tester.getRect(find.byKey(positionKey));
      expect(leaving.center.dy, lessThan(800));
      await tester.tapAt(leaving.center);

      expect(positionTaps, 1);
      expect(contentTaps, 0);
      await tester.pumpAndSettle();
    });

    testWidgets('読み上げの操作は、出てくる位置バーに押し上げられる', (tester) async {
      await pumpReading(tester, readAloud: true);
      expect(tester.getRect(find.byKey(readAloudKey)).bottom, 800 - 8);

      await pumpFrame(
        tester,
        controlsVisible: true,
        readAloud: true,
        settle: false,
      );
      await advance(tester, const Duration(milliseconds: 100));
      expect(
        tester.getRect(find.byKey(readAloudKey)).bottom,
        tester.getRect(find.byKey(positionKey)).top - 8,
      );

      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(readAloudKey)).bottom, shownBar.top - 8);
    });

    testWidgets('端末でアニメーションを止めていれば、動かさずに出し入れする', (tester) async {
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await pumpFrame(tester, insets: barsShown);

      await pumpFrame(
        tester,
        controlsVisible: true,
        insets: barsShown,
        settle: false,
      );
      expect(tester.getRect(find.byKey(positionKey)), shownBar);
      expect(tester.getRect(find.byType(AppBar)).bottom, shownControlsBottom);

      await pumpFrame(tester, insets: barsShown, settle: false);
      expect(find.byKey(positionKey), findsNothing);
      expect(find.byType(AppBar), findsNothing);
    });
  });

  group('操作バーを出している間、本文を縮めて収める（縦書き）', () {
    for (final readAloud in const [false, true]) {
      testWidgets(readAloud ? '読み上げ中は、板にも隠れない' : '上下のバーに隠れない', (tester) async {
        await pumpFrame(
          tester,
          insets: barsShown,
          fitsContent: true,
          readAloud: readAloud,
        );
        await pumpFrame(tester, fitsContent: true, readAloud: readAloud);
        final reading = contentRect(tester);
        final size = tester.getSize(find.byKey(contentKey));

        await pumpFrame(
          tester,
          controlsVisible: true,
          insets: barsShown,
          fitsContent: true,
          readAloud: readAloud,
        );

        final fitted = contentRect(tester);
        final under = readAloud ? readAloudKey : positionKey;
        expect(
          fitted.top,
          moreOrLessEquals(tester.getRect(find.byType(AppBar)).bottom),
        );
        expect(
          fitted.bottom,
          lessThanOrEqualTo(tester.getRect(find.byKey(under)).top + 0.01),
        );
        expect(fitted.center.dx, moreOrLessEquals(200));
        // 枠の大きさは変えない（ページを分割し直さない）
        expect(tester.getSize(find.byKey(contentKey)), size);

        await pumpFrame(tester, fitsContent: true, readAloud: readAloud);
        expect(contentRect(tester), reading);
      });
    }
  });

  testWidgets('タブレットでは、位置バーを広げすぎず中央に置く', (tester) async {
    await pumpFrame(
      tester,
      size: const Size(800, 1280),
      controlsVisible: true,
    );

    final bar = tester.getRect(find.byKey(positionKey));
    expect(bar.width, ReaderFrame.toolsMaxWidth);
    expect(bar.center.dx, 400);
    expect(bar.bottom, 1280);
  });

  group('画面の向き', () {
    testWidgets('向きが変わったら、端末の余白を覚え直す', (tester) async {
      await pumpFrame(tester, insets: barsShown);
      await pumpFrame(tester);
      expect(contentRect(tester).top, 0);

      // 横向き。左に欠き込みが来る
      await pumpFrame(
        tester,
        size: const Size(800, 400),
        insets: const FakeViewPadding(left: 32),
      );

      expect(contentRect(tester), const Rect.fromLTRB(32, 0, 800, 400));
    });
  });
}
