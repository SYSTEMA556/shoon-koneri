import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_appearance.dart';
import 'package:novelty/reader/reader_touch.dart';
import 'package:novelty/reader/reader_touch_surface.dart';
import 'package:novelty/reader/tap_zone_guide.dart';

/// 読書画面の指の受け口が、ほかの部品と取り合わずに操作を返すことを確かめる。
void main() {
  const zones = TapZoneConfig(layout: TapZoneLayout.sides, sizePercent: 30);
  const center = Offset(200, 300);
  const leftEdge = Offset(20, 300);

  // 縦に流れる一覧（指の縦の動きを受け取る部品）
  Widget verticalList() => ListView.builder(
    itemCount: 200,
    itemExtent: 50,
    itemBuilder: (_, index) => Text('row $index'),
  );

  /// 受け口を組み立て、返ってきた操作をためる一覧を返す。
  Future<List<ReaderIntent>> pumpSurface(
    WidgetTester tester, {
    Widget child = const SizedBox.expand(),
    TapZoneConfig? zones,
    bool isVertical = true,
    bool canPin = true,
    double guideOpacity = 0,
    ValueChanged<Offset>? onDoubleTap,
    EdgeInsets padding = EdgeInsets.zero,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 600);
    final intents = <ReaderIntent>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          // 端末のしきい値を Android と同じ 8 にする
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              gestureSettings: const DeviceGestureSettings(touchSlop: 8),
            ),
            child: Scaffold(
              body: Padding(
                padding: padding,
                child: ReaderTouchSurface(
                  zones: zones,
                  guideOpacity: guideOpacity,
                  isVertical: isVertical,
                  canPin: canPin,
                  onIntent: intents.add,
                  onDoubleTap: onDoubleTap,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return intents;
  }

  /// 振動の合図の呼び出しをためる一覧を返す。
  List<String> recordHaptics(WidgetTester tester) {
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return haptics;
  }

  group('タップ', () {
    testWidgets('ほかに受け取る部品が無ければ、メニュー', (tester) async {
      final intents = await pumpSurface(tester);

      await tester.tapAt(center);

      expect(intents, [ReaderIntent.menu]);
    });

    testWidgets('ページボタンが有効なら、触れた場所の操作', (tester) async {
      final intents = await pumpSurface(tester, zones: zones);

      await tester.tapAt(leftEdge);
      await tester.tapAt(center);

      expect(intents, [ReaderIntent.next, ReaderIntent.menu]);
    });

    testWidgets('スクロールする部品の上でも、動かさなければタップ', (tester) async {
      final intents = await pumpSurface(tester, child: verticalList());

      await tester.tapAt(center);

      expect(intents, [ReaderIntent.menu]);
    });

    testWidgets('子のボタンが受け取ったタップは、操作にしない', (tester) async {
      var pressed = 0;
      final intents = await pumpSurface(
        tester,
        child: Center(
          child: ElevatedButton(
            onPressed: () => pressed++,
            child: const Text('button'),
          ),
        ),
      );

      await tester.tap(find.text('button'));

      expect(pressed, 1);
      expect(intents, isEmpty);
    });

    testWidgets('指が2本になったら取り消す', (tester) async {
      final intents = await pumpSurface(tester);

      final first = await tester.createGesture(pointer: 1);
      final second = await tester.createGesture(pointer: 2);
      await first.down(center);
      await second.down(leftEdge);
      await second.up();
      await first.up();

      expect(intents, isEmpty);
      // 次のタッチは普通に受け取れる
      await tester.tapAt(center);
      expect(intents, [ReaderIntent.menu]);
    });
  });

  group('スクロールとの取り合い', () {
    testWidgets('スクロールが受け取った動きは、操作にしない', (tester) async {
      final intents = await pumpSurface(tester, child: verticalList());

      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pumpAndSettle();

      expect(intents, isEmpty);
      expect(find.text('row 0'), findsNothing);
    });

    testWidgets('入れ子のスクロールでも、どちらの向きも操作にしない', (tester) async {
      final intents = await pumpSurface(
        tester,
        child: PageView(
          scrollDirection: Axis.vertical,
          children: [
            ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 200,
              itemExtent: 50,
              itemBuilder: (_, index) => Text('col $index'),
            ),
            const Text('second page'),
          ],
        ),
      );

      await tester.dragFrom(center, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(find.text('col 0'), findsNothing);

      await tester.dragFrom(center, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('second page'), findsOneWidget);

      expect(intents, isEmpty);
    });

    testWidgets('指で流した本文を止めるタッチは、操作にしない', (tester) async {
      final intents = await pumpSurface(tester, child: verticalList());

      await tester.fling(find.byType(ListView), const Offset(0, -300), 3000);
      await tester.pump(const Duration(milliseconds: 100));
      // まだ流れている途中で触れて止める
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(intents, isEmpty);

      // 止まってからのタップは操作になる
      await tester.tapAt(center);
      expect(intents, [ReaderIntent.menu]);
    });

    testWidgets('自分で動かしている途中（ページ送りの動き）のタップは受け取る', (tester) async {
      final controller = PageController();
      addTearDown(controller.dispose);
      final intents = await pumpSurface(
        tester,
        child: PageView(
          controller: controller,
          children: const [Text('one'), Text('two'), Text('three')],
        ),
      );

      final moving = controller.animateToPage(
        1,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      await moving;

      expect(intents, [ReaderIntent.menu]);
    });
  });

  group('どの部品も受け取らなかった動き', () {
    testWidgets('しきい値を超えて動かすと、動いた向きのページ送り', (tester) async {
      final intents = await pumpSurface(tester);

      await tester.dragFrom(center, const Offset(12, 0));
      await tester.dragFrom(center, const Offset(-60, 0));

      expect(intents, [ReaderIntent.next, ReaderIntent.previous]);
    });

    testWidgets('直交する向きの動きは、操作にしない', (tester) async {
      final intents = await pumpSurface(tester);

      await tester.dragFrom(center, const Offset(0, -60));

      expect(intents, isEmpty);
    });

    testWidgets('スクロールが受け取らない向きの動きは、ページ送りになる', (tester) async {
      // 縦書き（横が本文の進む軸）で、下にあるのは縦に流れる部品だけ
      final intents = await pumpSurface(tester, child: verticalList());

      await tester.dragFrom(center, const Offset(60, 0));

      expect(intents, [ReaderIntent.next]);
      expect(find.text('row 0'), findsOneWidget);
    });

    testWidgets('マウスのドラッグは、スクロールが受け取らないのでページ送りになる', (tester) async {
      // 横書き（縦が本文の進む軸）。マウスのドラッグでは一覧は流れない
      final intents = await pumpSurface(
        tester,
        child: verticalList(),
        isVertical: false,
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: center);
      await mouse.down(center);
      await mouse.moveBy(const Offset(0, -80));
      await mouse.up();
      await mouse.removePointer();

      expect(intents, [ReaderIntent.next]);
      expect(find.text('row 0'), findsOneWidget);
    });
  });

  group('長押し', () {
    testWidgets('0.5 秒で合図の振動が出て、離すとしおり', (tester) async {
      final haptics = recordHaptics(tester);
      final intents = await pumpSurface(tester, zones: zones);

      final gesture = await tester.createGesture();
      await gesture.down(leftEdge);
      await tester.pump(const Duration(milliseconds: 499));
      expect(haptics, isEmpty);
      await tester.pump(const Duration(milliseconds: 2));
      expect(haptics, ['HapticFeedbackType.selectionClick']);
      // 離すまでは何も起きない
      expect(intents, isEmpty);

      await gesture.up(timeStamp: const Duration(milliseconds: 600));
      expect(intents, [ReaderIntent.pin]);
    });

    testWidgets('しおりを使えない画面では、合図を出さず、離すとタップ', (tester) async {
      final haptics = recordHaptics(tester);
      final intents = await pumpSurface(tester, canPin: false);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up(timeStamp: const Duration(milliseconds: 600));

      expect(haptics, isEmpty);
      expect(intents, [ReaderIntent.menu]);
    });

    testWidgets('合図のあとに動かしたら、しおりではなくページ送り', (tester) async {
      final haptics = recordHaptics(tester);
      final intents = await pumpSurface(tester);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      expect(haptics, hasLength(1));
      await gesture.moveBy(
        const Offset(40, 0),
        timeStamp: const Duration(milliseconds: 700),
      );
      await gesture.up(timeStamp: const Duration(milliseconds: 800));

      expect(intents, [ReaderIntent.next]);
    });

    testWidgets('押してから動かしても、スクロールは受け取れる', (tester) async {
      final intents = await pumpSurface(tester, child: verticalList());

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveBy(
        const Offset(0, -20),
        timeStamp: const Duration(milliseconds: 700),
      );
      await gesture.moveBy(
        const Offset(0, -200),
        timeStamp: const Duration(milliseconds: 800),
      );
      await gesture.up(timeStamp: const Duration(milliseconds: 900));
      await tester.pumpAndSettle();

      expect(intents, isEmpty);
      expect(find.text('row 0'), findsNothing);
    });

    testWidgets('0.5 秒より前に動かしたら、合図は出さない', (tester) async {
      final haptics = recordHaptics(tester);
      final intents = await pumpSurface(tester);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await gesture.moveBy(
        const Offset(0, 30),
        timeStamp: const Duration(milliseconds: 100),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up(timeStamp: const Duration(milliseconds: 700));

      expect(haptics, isEmpty);
      expect(intents, isEmpty);
    });

    testWidgets('ほかの部品が受け取ったら、合図は出さない', (tester) async {
      final haptics = recordHaptics(tester);
      await pumpSurface(tester, child: verticalList());

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await gesture.moveBy(
        const Offset(0, -40),
        timeStamp: const Duration(milliseconds: 100),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up(timeStamp: const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(haptics, isEmpty);
    });

    testWidgets('ほかの部品が受け取った指の待ちは、次の指に持ち越さない', (tester) async {
      final haptics = recordHaptics(tester);
      final intents = await pumpSurface(tester, child: verticalList());

      // 1本目: 流す（0.3 秒かけて動かすので、待ちは 0.5 秒に届く前に終わる）
      await tester.flingFrom(center, const Offset(0, -300), 1000);
      await tester.pump(const Duration(milliseconds: 50));

      // 2本目: 流れている本文を止めて、そのまま押し続ける。
      // 1本目の待ちが残っていると、ここで合図が出てしまう
      final gesture = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.up(timeStamp: const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(haptics, isEmpty);
      expect(intents, isEmpty);
    });
  });

  group('ダブルタップ', () {
    const wait = Duration(milliseconds: 300);
    const soon = Duration(milliseconds: 100);

    test('見分ける境目は、Flutter の標準のダブルタップと同じ', () {
      const rules = ReaderTouchRules();
      expect(rules.doubleTapWindow, kDoubleTapTimeout);
      expect(rules.doubleTapSlop, kDoubleTapSlop);
    });

    testWidgets('見分けている間は、1回のタップは 0.3 秒たってから操作になる', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(tester, onDoubleTap: doubleTaps.add);

      await tester.tapAt(center);
      expect(intents, isEmpty);
      await tester.pump(const Duration(milliseconds: 299));
      expect(intents, isEmpty);
      await tester.pump(const Duration(milliseconds: 2));

      expect(intents, [ReaderIntent.menu]);
      expect(doubleTaps, isEmpty);
    });

    testWidgets('続けて2回たたくと、2回目の場所を知らせ、操作にはしない', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(tester, onDoubleTap: doubleTaps.add);

      await tester.tapAt(center);
      await tester.pump(soon);
      await tester.tapAt(center + const Offset(10, 4));
      await tester.pump(wait * 2);

      expect(doubleTaps, [center + const Offset(10, 4)]);
      expect(intents, isEmpty);
    });

    testWidgets('知らせる場所は、画面全体での場所', (tester) async {
      final doubleTaps = <Offset>[];
      await pumpSurface(
        tester,
        onDoubleTap: doubleTaps.add,
        // 受け口が、画面の途中から始まっている
        padding: const EdgeInsets.only(left: 30, top: 120),
      );

      await tester.tapAt(center);
      await tester.pump(soon);
      await tester.tapAt(center);

      expect(doubleTaps, [center]);
    });

    testWidgets('ページボタンの上でも、2回たたけばページは動かない', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(
        tester,
        zones: zones,
        onDoubleTap: doubleTaps.add,
      );

      await tester.tapAt(leftEdge);
      await tester.pump(soon);
      await tester.tapAt(leftEdge);
      await tester.pump(wait * 2);

      expect(doubleTaps, [leftEdge]);
      expect(intents, isEmpty);
    });

    testWidgets('スクロールする部品の上でも、2回たたけば知らせる', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(
        tester,
        child: verticalList(),
        onDoubleTap: doubleTaps.add,
      );

      await tester.tapAt(center);
      await tester.pump(soon);
      await tester.tapAt(center);
      await tester.pump(wait * 2);

      expect(doubleTaps, [center]);
      expect(intents, isEmpty);
    });

    testWidgets('離れた2か所を続けてたたくと、1回のタップが2つ', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(
        tester,
        zones: zones,
        onDoubleTap: doubleTaps.add,
      );

      await tester.tapAt(leftEdge);
      await tester.pump(soon);
      // 2つ目に触れた時点で、1つ目が操作になる
      final gesture = await tester.startGesture(center);
      expect(intents, [ReaderIntent.next]);
      await gesture.up();
      await tester.pump(wait + soon);

      expect(intents, [ReaderIntent.next, ReaderIntent.menu]);
      expect(doubleTaps, isEmpty);
    });

    testWidgets('0.3 秒を過ぎてからの2回目は、別々のタップ', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(tester, onDoubleTap: doubleTaps.add);

      await tester.tapAt(center);
      await tester.pump(wait + const Duration(milliseconds: 1));
      await tester.tapAt(center);
      await tester.pump(wait + const Duration(milliseconds: 1));

      expect(intents, [ReaderIntent.menu, ReaderIntent.menu]);
      expect(doubleTaps, isEmpty);
    });

    testWidgets('2回目は、触れるのが間に合えば、離すのは遅くてもよい', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(
        tester,
        canPin: false,
        onDoubleTap: doubleTaps.add,
      );

      await tester.tapAt(center);
      await tester.pump(soon);
      final gesture = await tester.startGesture(center);
      // 触れている間に 0.3 秒を過ぎても、1回目は操作にならない
      await tester.pump(wait);
      expect(intents, isEmpty);
      await gesture.up();

      expect(doubleTaps, [center]);
      expect(intents, isEmpty);
    });

    testWidgets('タップのあとの動かす操作は、タップ・ページ送りの順', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(tester, onDoubleTap: doubleTaps.add);

      await tester.tapAt(center);
      await tester.pump(soon);
      await tester.dragFrom(center, const Offset(60, 0));

      expect(intents, [ReaderIntent.menu, ReaderIntent.next]);
      expect(doubleTaps, isEmpty);
    });

    testWidgets('2回目をスクロールが受け取ったら、1回目だけ操作になる', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(
        tester,
        child: verticalList(),
        onDoubleTap: doubleTaps.add,
      );

      await tester.tapAt(center);
      await tester.pump(soon);
      await tester.dragFrom(center, const Offset(0, -80));
      await tester.pump(wait * 2);

      expect(intents, [ReaderIntent.menu]);
      expect(doubleTaps, isEmpty);
    });

    testWidgets('動かす操作と長押しは、待たない', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(tester, onDoubleTap: doubleTaps.add);

      await tester.dragFrom(center, const Offset(60, 0));
      expect(intents, [ReaderIntent.next]);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up(timeStamp: const Duration(milliseconds: 600));
      expect(intents, [ReaderIntent.next, ReaderIntent.pin]);
      expect(doubleTaps, isEmpty);
    });

    testWidgets('待っている間に見分けをやめても、時間が過ぎればタップになる', (tester) async {
      final doubleTaps = <Offset>[];
      final waiting = await pumpSurface(tester, onDoubleTap: doubleTaps.add);
      await tester.tapAt(center);
      await tester.pump(soon);

      // 読み上げが止まるなどして、見分けなくなった
      final after = await pumpSurface(tester);
      await tester.pump(wait);

      // 操作は、今の受け取り先へ渡る
      expect(waiting, isEmpty);
      expect(after, [ReaderIntent.menu]);
      expect(doubleTaps, isEmpty);
    });

    testWidgets('待っている間に画面が閉じても、何も起きない', (tester) async {
      final doubleTaps = <Offset>[];
      final intents = await pumpSurface(tester, onDoubleTap: doubleTaps.add);

      await tester.tapAt(center);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(wait * 2);

      expect(intents, isEmpty);
      expect(doubleTaps, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('待ちは、画面が閉じるときに片付ける', (tester) async {
      await pumpSurface(tester, onDoubleTap: (_) {});

      await tester.tapAt(center);
      await tester.pumpWidget(const SizedBox());

      // 待ちが残っていれば、テストの終わりに「タイマーが残っている」で落ちる
    });
  });

  group('後始末', () {
    testWidgets('指が触れている間に画面が閉じても、何も起きない', (tester) async {
      final haptics = recordHaptics(tester);
      final intents = await pumpSurface(tester);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 100));
      // 触れたまま、受け口ごと画面を外す
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up(timeStamp: const Duration(milliseconds: 700));
      await tester.pump();

      expect(intents, isEmpty);
      expect(haptics, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('取り消された指（システムに奪われた指）は、操作にしない', (tester) async {
      final haptics = recordHaptics(tester);
      final intents = await pumpSurface(tester);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.cancel();
      await tester.pump(const Duration(milliseconds: 600));

      expect(intents, isEmpty);
      expect(haptics, isEmpty);

      // 次のタップは、ふつうに受け取る
      await tester.tapAt(center);
      expect(intents, [ReaderIntent.menu]);
    });
  });

  group('ページボタンの目印', () {
    testWidgets('濃さが 0 より大きければ出す', (tester) async {
      await pumpSurface(tester, zones: zones, guideOpacity: 0.3);

      expect(find.byType(TapZoneGuide), findsOneWidget);
      // 目印は指を受け取らない
      expect(tester.takeException(), isNull);
    });

    testWidgets('濃さが 0、またはページボタンが無効なら出さない', (tester) async {
      await pumpSurface(tester, zones: zones);
      expect(find.byType(TapZoneGuide), findsNothing);

      await pumpSurface(tester, guideOpacity: 0.3);
      expect(find.byType(TapZoneGuide), findsNothing);
    });

    testWidgets('目印の上のタップも、下と同じ操作になる', (tester) async {
      final intents = await pumpSurface(
        tester,
        zones: zones,
        guideOpacity: 0.3,
      );

      await tester.tapAt(leftEdge);

      expect(intents, [ReaderIntent.next]);
    });
  });
}
