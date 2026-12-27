import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/body_range.dart';
import 'package:novelty/widgets/novel_content_view.dart';

/// 横書きで、色を付けた文（読み上げ中の文）が画面の外に出たら、見える所へ
/// 自動で動かすことを確かめる。
void main() {
  // 1行が6文字＋改行で、60行。本文位置は行ごとに 7 ずつ進み、行の高さは 30
  final content = <NovelContentElement>[
    for (var i = 0; i < 60; i++) ...[
      NovelContentElement.plainText('一二三四五。'),
      NovelContentElement.newLine(),
    ],
  ];

  // 画面の高さは 600（見えている帯は上から 510 まで、行き先は上から 120）
  Future<ScrollController> pumpAt(
    WidgetTester tester, {
    required int? line,
    double from = 0,
    ScrollController? reuse,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 600);
    final controller = reuse ?? ScrollController(initialScrollOffset: from);
    if (reuse == null) addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: controller,
            child: DefaultTextStyle(
              style: const TextStyle(fontSize: 20, height: 1.5),
              child: NovelContentView(
                elements: content,
                isRubyEnabled: false,
                highlight: line == null
                    ? null
                    : BodyHighlight(
                        BodyRange(line * 7, line * 7 + 6),
                        Colors.yellow,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  // 色を付ける文を第 [line] 行に移したあとの、スクロール位置
  Future<double> offsetAfter(
    WidgetTester tester, {
    required int line,
    double from = 0,
  }) async {
    // 前の確かめの画面を片付けてから、決めた位置で作り直す
    await tester.pumpWidget(const SizedBox());
    final controller = await pumpAt(tester, line: null, from: from);
    await pumpAt(tester, line: line, reuse: controller);
    return controller.offset;
  }

  // 目印（色を付けた文の頭）は、第 n 行なら上から 30n + 27.5 の所にある

  testWidgets('見えている帯（画面の上から 85%）の中の文なら、動かさない', (tester) async {
    // 帯は 0〜510。第16行の目印は 507.5
    expect(await offsetAfter(tester, line: 0), 0);
    expect(await offsetAfter(tester, line: 16), 0);
    // 帯は 900〜1410。第30行は 927.5、第46行は 1407.5
    expect(await offsetAfter(tester, line: 30, from: 900), 900);
    expect(await offsetAfter(tester, line: 46, from: 900), 900);
  });

  testWidgets('帯より下の文なら、画面の上から2割の所に来るよう動かす', (tester) async {
    // 第17行の目印は 537.5（帯の外）。行き先は 537.5 - 120
    expect(await offsetAfter(tester, line: 17), 417.5);
    expect(await offsetAfter(tester, line: 30), 807.5);
  });

  testWidgets('画面より上の文でも、同じ所に来るよう戻す', (tester) async {
    // 第29行の目印は 897.5（900 より上）。行き先は 897.5 - 120
    expect(await offsetAfter(tester, line: 29, from: 900), 777.5);
    expect(await offsetAfter(tester, line: 4, from: 900), 27.5);
  });

  testWidgets('行き先は、動ける範囲（0〜1230）に収める', (tester) async {
    expect(await offsetAfter(tester, line: 3, from: 900), 0);
    expect(await offsetAfter(tester, line: 47, from: 900), 1230);
    expect(await offsetAfter(tester, line: 59), 1230);
  });

  testWidgets('色を付ける文が無ければ、動かさない', (tester) async {
    final controller = await pumpAt(tester, line: null, from: 900);

    expect(controller.offset, 900);
  });
}
