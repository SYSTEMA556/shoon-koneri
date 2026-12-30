import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/read_aloud/pronunciation/reading_dictionary.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar.dart';
import 'package:novelty/read_aloud/ui/reading_fix_sheet.dart';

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
  test('文を、押せる言葉とそれ以外に分ける', () {
    expect(
      [
        for (final p in splitFixableWords('玉葉妃から届いた、Eメールだ。'))
          p.isWord ? '[${p.text}]' : p.text,
      ].join(),
      '[玉葉妃]から[届]いた、[E][メール]だ。',
    );
    expect(splitFixableWords('……'), [(text: '……', isWord: false)]);
  });

  testWidgets('再生バーから、言葉を押して読みを登録できる', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 1280)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ReadAloudController(
      document: SpeechDocument.fromElements([
        PlainText('風が吹いた。玉葉妃は笑った。'),
      ]),
      engine: _Silent(),
      dictionaryScope: 'local:test',
    )..seekToSegment(1);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReadAloudTools(controller: controller)),
      ),
    );
    await tester.tap(find.text('読みを直す'));
    await tester.pumpAndSettle();
    // ひとつ前の文の言葉も選べる
    expect(find.text('風'), findsOneWidget);
    await tester.tap(find.text('玉葉妃'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ぎょくようひ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存して読み直す'));
    await tester.pumpAndSettle();

    const rule = ReadingRule(
      surface: '玉葉妃',
      reading: 'ぎょくようひ',
      scope: 'local:test',
    );
    expect(ReadingDictionary.shared.rules, contains(rule));
    await ReadingDictionary.shared.remove(rule);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
