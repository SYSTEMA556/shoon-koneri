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
    expect(tester.takeException(), isNull);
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

  testWidgets('タブレットでは、板を広げすぎず中央に置く', (tester) async {
    await pumpDock(tester, size: const Size(800, 1280));
    await tester.tap(find.text('読み上げ'));
    await tester.pumpAndSettle();

    final panel = tester.getRect(
      find
          .descendant(
            of: find.byType(ReadAloudBar),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(panel.width, ReaderFrame.toolsMaxWidth);
    expect(panel.center.dx, 400);
  });

  testWidgets('一度も読み上げずに画面を閉じても、例外を出さない', (tester) async {
    await pumpDock(tester);

    await tester.pumpWidget(const SizedBox.shrink());

    expect(tester.takeException(), isNull);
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

  testWidgets('狭い画面で文字を大きくしても、開く途中も含めてはみ出さない', (tester) async {
    await pumpDock(tester, size: const Size(320, 480), textScale: 2);
    await tester.tap(find.text('読み上げ'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    }
    expect(find.text('よみがなを修正').hitTestable(), findsOneWidget);
  });
}
