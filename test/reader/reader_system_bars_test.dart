import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/reader/reader_system_bars.dart';

/// 読書画面の代わり。[hidden] の間、端末のバーを隠す。
class _Reader extends HookConsumerWidget {
  const _Reader({this.hidden = true, super.key});

  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useReaderSystemBars(ref, hidden: hidden);
    return const SizedBox();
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
    const hiddenByOne = SystemBarsHidden();

    test('出しているときに画面が隠したがったら、隠すよう頼む', () {
      final step = reduceSystemBars(shown, const SystemBarsHeld());

      expect(step.request, SystemUiMode.immersiveSticky);
      expect((step.state as SystemBarsHidden).isLastScreen, isTrue);
    });

    test('隠しているときに別の画面が加わっても、何も頼まない', () {
      final step = reduceSystemBars(hiddenByOne, const SystemBarsHeld());

      expect(step.request, isNull);
      expect((step.state as SystemBarsHidden).isLastScreen, isFalse);
    });

    test('ほかに隠したい画面が残っていれば、取り下げても隠したまま', () {
      final byTwo = reduceSystemBars(hiddenByOne, const SystemBarsHeld()).state;

      final step = reduceSystemBars(byTwo, const SystemBarsReleased());

      expect(step.request, isNull);
      expect((step.state as SystemBarsHidden).isLastScreen, isTrue);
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
        SystemBarsHeld(),
        SystemBarsHeld(),
        SystemBarsHeld(),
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

  test('ナビゲーションバーを残すよう頼まれたら、状態バーだけを隠す', () {
    final step = reduceSystemBars(
      const SystemBarsShown(),
      const SystemBarsHeld(keepsNavigation: true),
    );

    expect(step.state, isA<SystemBarsHidden>());
    expect(step.request, SystemUiMode.manual);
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

    testWidgets('隠すと決めている間だけ隠す（操作バーを出したら端末のバーも出す）', (tester) async {
      await pump(tester, const _Reader());
      expect(requests, ['隠す']);

      // 操作バーを出した
      await pump(tester, const _Reader(hidden: false));
      expect(requests, ['隠す', '出す']);

      // 操作バーを隠した
      await pump(tester, const _Reader());
      expect(requests, ['隠す', '出す', '隠す']);
    });

    testWidgets('初めから出すと決めていれば、何も頼まない', (tester) async {
      await pump(tester, const _Reader(hidden: false));
      await pump(tester, const SizedBox());

      expect(requests, isEmpty);
    });

    testWidgets('画面を閉じたら、出す', (tester) async {
      await pump(tester, const _Reader());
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
  });
}
