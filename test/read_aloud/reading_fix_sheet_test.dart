import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/read_aloud/pronunciation/reading_dictionary.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar.dart';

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
        home: Scaffold(body: ReadAloudBar(controller: controller)),
      ),
    );
    await tester.tap(find.text('よみがなを修正'));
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

  testWidgets('足りない欄があると、保存せずに理由を出す', (tester) async {
    const wordError = '直したい言葉を、上から押すか入力してください';
    const readingError = '読みを入れてください';
    tester.view
      ..physicalSize = const Size(800, 1280)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ReadAloudController(
      document: SpeechDocument.fromElements([PlainText('玉葉妃は笑った。')]),
      engine: _Silent(),
      dictionaryScope: 'local:test',
    );
    addTearDown(controller.dispose);
    final rulesBefore = [...ReadingDictionary.shared.rules];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReadAloudBar(controller: controller)),
      ),
    );
    await tester.tap(find.text('よみがなを修正'));
    await tester.pumpAndSettle();
    // 開いただけでは、まだ叱らない
    expect(find.text(wordError), findsNothing);
    expect(find.text(readingError), findsNothing);

    await tester.tap(find.text('保存して読み直す'));
    await tester.pumpAndSettle();
    expect(find.text(wordError), findsOneWidget);
    expect(find.text(readingError), findsOneWidget);
    expect(ReadingDictionary.shared.rules, rulesBefore);

    // 入れた欄の理由だけが消える
    await tester.tap(find.text('玉葉妃'));
    await tester.pumpAndSettle();
    expect(find.text(wordError), findsNothing);
    expect(find.text(readingError), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'ぎょくようひ');
    await tester.pumpAndSettle();
    expect(find.text(readingError), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
