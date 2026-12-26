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
    useReaderSystemBars(ref);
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

  group('systemBarsModeFor（隠したい画面の数から、端末への頼みごとを決める）', () {
    test('最初の1つが隠したがったら、隠す', () {
      expect(
        systemBarsModeFor(before: 0, after: 1),
        SystemUiMode.immersiveSticky,
      );
    });

    test('最後の1つがやめたら、出す', () {
      expect(
        systemBarsModeFor(before: 1, after: 0),
        SystemUiMode.edgeToEdge,
      );
    });

    test('ほかにも隠したい画面が残っていれば、何も頼まない', () {
      expect(systemBarsModeFor(before: 1, after: 2), isNull);
      expect(systemBarsModeFor(before: 2, after: 1), isNull);
      expect(systemBarsModeFor(before: 3, after: 2), isNull);
    });

    test('数が変わらなければ、何も頼まない', () {
      expect(systemBarsModeFor(before: 0, after: 0), isNull);
      expect(systemBarsModeFor(before: 1, after: 1), isNull);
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
  });
}
