import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_layout.dart';
import 'package:novelty/read_aloud/ui/read_aloud_start_button.dart';
import 'package:novelty/reader/reader_frame.dart';
import 'package:novelty/widgets/motion.dart';

class _Silent implements SpeechEngine {
  @override
  Future<void> apply(
    SpeechProsody prosody, {
    String? voice,
    SpeechDirection? direction,
  }) async {}

  @override
  Future<void> prefetch(
    String text,
    SpeechProsody prosody, {
    String? voice,
    SpeechDirection? direction,
    int ahead = 1,
  }) async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  late ReadAloudController controller;

  setUp(() {
    controller = ReadAloudController(
      document: SpeechDocument.fromElements([
        PlainText('風が吹いた。玉葉妃は笑った。'),
      ]),
      engine: _Silent(),
    );
  });

  tearDown(() => controller.dispose());

  Future<void> pumpDock(
    WidgetTester tester, {
    bool still = false,
    double textScale = 1,
    Size size = const Size(400, 800),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            disableAnimations: still,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: SizedBox(
                  height: readAloudBandHeight(context),
                  child: ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => ReadAloudDock(
                      controller: controller,
                      onStart: () {
                        unawaited(controller.playFrom(0));
                        unawaited(controller.pause());
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('押すとボタンが板に開き、速さとよみがなの修正が出たままになる', (tester) async {
    await pumpDock(tester);
    expect(find.byType(ReadAloudStartButton), findsOneWidget);
    expect(find.text('よみがなを修正'), findsNothing);

    await tester.tap(find.text('読み上げ'));
    await tester.pumpAndSettle();

    expect(controller.isActive, isTrue);
    expect(find.byType(ReadAloudStartButton), findsNothing);
    expect(find.text('よみがなを修正').hitTestable(), findsOneWidget);
    expect(find.textContaining('倍').hitTestable(), findsOneWidget);
  });

  testWidgets('終えると、板が縮んで始めるボタンに戻る', (tester) async {
    await pumpDock(tester);
    await tester.tap(find.text('読み上げ'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('読み上げを終える'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // 縮んでいる途中は、まだ板のまま
    expect(find.byType(ReadAloudBar), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.byType(ReadAloudBar), findsNothing);
    expect(find.byType(ReadAloudStartButton), findsOneWidget);
  });

  /// 開ききった板そのもの（中のボタンではなく、いちばん外の面）。
  Finder findPanel() => find
      .descendant(
        of: find.byType(ReadAloudBar),
        matching: find.byType(Material),
      )
      .first;

  testWidgets('タブレットでは、板を広げすぎず中央に置く', (tester) async {
    await pumpDock(tester, size: const Size(800, 1280));
    await tester.tap(find.text('読み上げ'));
    await tester.pumpAndSettle();

    final panel = tester.getRect(findPanel());
    expect(panel.width, ReaderFrame.toolsMaxWidth);
    expect(panel.center.dx, 400);
  });

  testWidgets('円盤の大きさは、ボタンが板に開いても変わらない', (tester) async {
    await pumpDock(tester);
    final discInButton = tester.getSize(
      find.descendant(
        of: find.byType(ReadAloudStartButton),
        matching: find.byType(DecoratedBox),
      ),
    );

    await tester.tap(find.text('読み上げ'));
    await tester.pumpAndSettle();
    final discInPanel = tester.getSize(
      find
          .descendant(
            of: find.ancestor(
              of: find.byType(PlayPauseIcon),
              matching: find.byType(IconButton),
            ),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(discInPanel, discInButton);
  });

  testWidgets('広い画面では、開いた板の再生ボタンも大きくする', (tester) async {
    Future<double> playButtonSizeOn(Size size) async {
      await pumpDock(tester, size: size);
      await tester.tap(find.text('読み上げ'));
      await tester.pumpAndSettle();
      final button = find.ancestor(
        of: find.byType(PlayPauseIcon),
        matching: find.byType(IconButton),
      );
      final side = tester.getSize(button).shortestSide;
      await controller.stop();
      await tester.pumpAndSettle();
      return side;
    }

    final onPhone = await playButtonSizeOn(const Size(400, 800));
    final onTablet = await playButtonSizeOn(const Size(800, 1280));
    expect(onPhone, greaterThanOrEqualTo(48));
    expect(onTablet, greaterThan(onPhone));
  });

  testWidgets('一度も読み上げずに閉じても、開き直せば読み上げを始められる', (tester) async {
    await pumpDock(tester);
    expect(find.byType(ReadAloudStartButton), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(find.byType(ReadAloudStartButton), findsNothing);

    await pumpDock(tester);
    await tester.tap(find.text('読み上げ'));
    await tester.pumpAndSettle();
    expect(controller.isActive, isTrue);
    expect(find.text('よみがなを修正').hitTestable(), findsOneWidget);
  });

  testWidgets('アニメーションを減らす設定なら、動かさずに切り替える', (tester) async {
    await pumpDock(tester, still: true);
    await tester.tap(find.text('読み上げ'));
    await tester.pump();
    await tester.pump();

    expect(find.text('よみがなを修正').hitTestable(), findsOneWidget);
    final bar = tester.widget<ReadAloudBar>(find.byType(ReadAloudBar));
    expect(bar.open.value, 1);
    await tester.pumpAndSettle();
  });

  for (final size in const [Size(320, 480), Size(800, 1280)]) {
    testWidgets('幅${size.width.toInt()}で文字を2倍にしても、操作が板の内側に収まる', (
      tester,
    ) async {
      await pumpDock(tester, size: size, textScale: 2);
      await tester.tap(find.text('読み上げ'));
      // はみ出しは、開く途中でも Flutter が例外にしてテストを落とす
      await tester.pumpAndSettle();

      final panel = tester.getRect(findPanel());
      expect(panel.left, greaterThanOrEqualTo(0));
      expect(panel.right, lessThanOrEqualTo(size.width));
      final tools = [
        find.byType(PlayPauseIcon),
        find.textContaining('倍'),
        find.text('よみがなを修正'),
        find.byTooltip('約30秒戻る'),
        find.byTooltip('読み上げを終える'),
      ];
      for (final tool in tools) {
        expect(tool.hitTestable(), findsOneWidget);
        final rect = tester.getRect(tool);
        expect(panel.contains(rect.topLeft), isTrue, reason: '$tool');
        expect(panel.contains(rect.bottomRight), isTrue, reason: '$tool');
      }
    });
  }
}
