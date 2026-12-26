import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/reader/reader_system_bars.dart';

/// 開いている間、端末のバーを隠す画面の代わり。
class _Reader extends HookConsumerWidget {
  const _Reader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hiddenBottomBarHeight = useReaderSystemBars(ref);
    return Text('$hiddenBottomBarHeight', textDirection: TextDirection.ltr);
  }
}

void main() {
  // 端末へ頼んだ表示モード（隠す・出す）を、順に記録する
  final requests = <String>[];

  setUp(() {
    requests.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
            requests.add(
              call.arguments == 'SystemUiMode.immersiveSticky' ? '隠す' : '出す',
            );
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('reduceSystemBars（端末のバーを出しているか、隠しているか）', () {
    const shown = SystemBarsShown();
    const hiddenByOne = SystemBarsHidden(bottomBarHeight: 48);

    test('出しているときに画面が隠したがったら、隠すよう頼み、そのときのバーの高さを覚える', () {
      final step = reduceSystemBars(
        shown,
        const SystemBarsHeld(bottomBarHeight: 48),
      );

      expect(step.request, SystemUiMode.immersiveSticky);
      final state = step.state as SystemBarsHidden;
      expect(state.bottomBarHeight, 48);
      expect(state.isLastScreen, isTrue);
    });

    test('隠しているときに別の画面が加わっても、何も頼まず、覚えた高さも変えない', () {
      // 隠したあとに届く高さは 0 なので、覚え直すと帯が潰れてしまう
      final step = reduceSystemBars(
        hiddenByOne,
        const SystemBarsHeld(bottomBarHeight: 0),
      );

      expect(step.request, isNull);
      final state = step.state as SystemBarsHidden;
      expect(state.bottomBarHeight, 48);
      expect(state.isLastScreen, isFalse);
    });

    test('ほかに隠したい画面が残っていれば、取り下げても隠したまま', () {
      final byTwo = reduceSystemBars(
        hiddenByOne,
        const SystemBarsHeld(bottomBarHeight: 0),
      ).state;

      final step = reduceSystemBars(byTwo, const SystemBarsReleased());

      expect(step.request, isNull);
      final state = step.state as SystemBarsHidden;
      expect(state.bottomBarHeight, 48);
      expect(state.isLastScreen, isTrue);
    });

    test('最後の画面が取り下げたら、出すよう頼み、出している状態に戻る', () {
      final step = reduceSystemBars(hiddenByOne, const SystemBarsReleased());

      expect(step.request, SystemUiMode.edgeToEdge);
      expect(step.state, isA<SystemBarsShown>());
    });

    test('出しているときに取り下げても、何も起きない', () {
      final step = reduceSystemBars(shown, const SystemBarsReleased());

      expect(step.request, isNull);
      expect(step.state, isA<SystemBarsShown>());
    });

    test('3つの画面が順に加わり、順に取り下げても、頼むのは最初と最後だけ', () {
      SystemBarsState state = shown;
      final requests = <SystemUiMode?>[];
      for (final event in const <SystemBarsEvent>[
        SystemBarsHeld(bottomBarHeight: 48),
        SystemBarsHeld(bottomBarHeight: 0),
        SystemBarsHeld(bottomBarHeight: 0),
        SystemBarsReleased(),
        SystemBarsReleased(),
        SystemBarsReleased(),
      ]) {
        final step = reduceSystemBars(state, event);
        state = step.state;
        requests.add(step.request);
      }

      expect(requests, [
        SystemUiMode.immersiveSticky,
        null,
        null,
        null,
        null,
        SystemUiMode.edgeToEdge,
      ]);
      expect(state, isA<SystemBarsShown>());
    });
  });

  group('ReaderSystemBars', () {
    test('隠したい画面がある間だけ隠し、無くなったら出す', () {
      final bars = ReaderSystemBars();

      final release = bars.hold();
      expect(requests, ['隠す']);

      release();
      expect(requests, ['隠す', '出す']);
    });

    test('2つ目が加わっても外れても、1つ目が残っていれば隠したまま', () {
      final bars = ReaderSystemBars();

      final first = bars.hold();
      final second = bars.hold();
      second();
      expect(requests, ['隠す']);

      first();
      expect(requests, ['隠す', '出す']);
    });

    test('あとから来た画面が残り、先の画面が外れても、隠したまま', () {
      final bars = ReaderSystemBars();

      final first = bars.hold();
      final second = bars.hold();
      first();
      expect(requests, ['隠す']);

      second();
      expect(requests, ['隠す', '出す']);
    });

    test('隠している間は、隠す前の下のバーの高さを覚えていて、出したら忘れる', () {
      final bars = ReaderSystemBars();
      expect(bars.hiddenBottomBarHeight, 0);

      final first = bars.hold(bottomBarHeight: 48);
      // あとから来た画面には、隠れたあとの高さ（0）が届いている
      final second = bars.hold();
      expect(bars.hiddenBottomBarHeight, 48);

      first();
      expect(bars.hiddenBottomBarHeight, 48);
      second();
      expect(bars.hiddenBottomBarHeight, 0);
    });

    test('同じ取り下げを2回呼んでも、1回ぶんしか数えない', () {
      final bars = ReaderSystemBars();

      final first = bars.hold();
      final second = bars.hold();
      first();
      first();
      expect(requests, ['隠す']);

      second();
      expect(requests, ['隠す', '出す']);
    });
  });

  group('useReaderSystemBars', () {
    Future<void> pump(WidgetTester tester, Widget home) => tester.pumpWidget(
      ProviderScope(child: MaterialApp(home: home)),
    );

    testWidgets('画面を開いている間だけ隠す', (tester) async {
      await pump(tester, const _Reader());
      expect(requests, ['隠す']);

      await pump(tester, const SizedBox());
      expect(requests, ['隠す', '出す']);
    });

    testWidgets('作り直されても、頼み直さない', (tester) async {
      await pump(tester, const _Reader());
      await pump(tester, const _Reader());
      await tester.pump();

      expect(requests, ['隠す']);
    });

    testWidgets('別の読書画面に入れ替わっても、隠したまま', (tester) async {
      // 入れ替えでは、新しい画面が先に作られ、古い画面があとから外れる
      await pump(tester, const _Reader(key: ValueKey('a')));
      await pump(tester, const _Reader(key: ValueKey('b')));
      await tester.pump();

      expect(requests, ['隠す']);
    });

    testWidgets('読書画面の上に別の読書画面を重ね、閉じても、下が残る間は隠したまま', (tester) async {
      await pump(tester, const _Reader());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));

      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const _Reader()),
        ),
      );
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();

      expect(requests, ['隠す']);
    });

    // 画面に出ている「隠す前の下のバーの高さ」
    double shownHeight(WidgetTester tester) =>
        double.parse(tester.widget<Text>(find.byType(Text)).data!);

    // 端末から届く余白（画素の数。画面の倍率は 2）
    void setInsets(
      WidgetTester tester, {
      double bottom = 0,
      double gestureBottom = 0,
    }) {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 2;
      tester.view.viewPadding = FakeViewPadding(bottom: bottom);
      tester.view.padding = FakeViewPadding(bottom: bottom);
      tester.view.systemGestureInsets = FakeViewPadding(bottom: gestureBottom);
    }

    testWidgets('隠す前の下のバーの高さを返し、隠れて 0 と届いても変えない', (tester) async {
      setInsets(tester, bottom: 96);
      await pump(tester, const _Reader());
      expect(shownHeight(tester), 48);

      // 端末のバーが隠れると、余白は 0 と届く
      setInsets(tester);
      await pump(tester, const _Reader());
      await tester.pump();

      expect(shownHeight(tester), 48);
    });

    testWidgets('ジェスチャーの領域のほうが高ければ、そちらを返す', (tester) async {
      setInsets(tester, bottom: 48, gestureBottom: 64);
      await pump(tester, const _Reader());

      expect(shownHeight(tester), 32);
    });

    testWidgets('別の読書画面に入れ替わっても、最初に覚えた高さを返す', (tester) async {
      setInsets(tester, bottom: 96);
      await pump(tester, const _Reader(key: ValueKey('a')));
      setInsets(tester);
      await pump(tester, const _Reader(key: ValueKey('b')));
      await tester.pump();

      expect(shownHeight(tester), 48);
    });

    testWidgets('閉じてから開き直したら、そのときの高さを覚え直す', (tester) async {
      setInsets(tester, bottom: 96);
      await pump(tester, const _Reader());
      await pump(tester, const SizedBox());

      setInsets(tester, bottom: 40);
      await pump(tester, const _Reader());

      expect(shownHeight(tester), 20);
    });
  });
}
