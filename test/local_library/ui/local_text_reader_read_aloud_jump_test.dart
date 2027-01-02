import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/ui/local_text_reader_page.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/read_aloud_start_button.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content_view.dart';
import 'package:tategaki/tategaki.dart';

/// 表示の形を選べる設定。
class _ReaderSettings extends Settings {
  _ReaderSettings({
    required this.isVertical,
    required this.hasTapZones,
    this.isReadAloudButtonAlwaysVisible = true,
  });

  final bool isVertical;
  final bool hasTapZones;
  final bool isReadAloudButtonAlwaysVisible;

  @override
  Future<AppSettings> build() async => AppSettings(
    fontSize: 20,
    isVertical: isVertical,
    themeMode: ThemeMode.system,
    lineHeight: 1.5,
    isIncognito: false,
    isPageFlip: false,
    isRubyEnabled: false,
    isReadAloudButtonAlwaysVisible: isReadAloudButtonAlwaysVisible,
    tapZoneEnabled: hasTapZones,
  );
}

/// ファイルに触らない保存先。
class _MemoryStore extends LocalLibraryStore {
  _MemoryStore() : super(Directory.systemTemp);

  @override
  Future<Map<String, ReadingPosition>> loadPositions() async => {};

  @override
  Future<void> savePositions(Map<String, ReadingPosition> positions) async {}
}

/// 声を出さず、止められるまで読み終わらないエンジン（読んだ文を覚える）。
class _HeldEngine implements SpeechEngine {
  final spoken = <String>[];
  Completer<void>? _speaking;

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
  Future<void> speak(String text) {
    spoken.add(text);
    final speaking = _speaking = Completer<void>();
    return speaking.future;
  }

  @override
  Future<void> stop() async {
    final speaking = _speaking;
    _speaking = null;
    if (speaking != null && !speaking.isCompleted) speaking.complete();
  }

  @override
  Future<void> dispose() => stop();
}

/// 手持ちの本の読書画面で、読み上げ中に本文を2回たたくと、その文へ読み上げが
/// 移ることを確かめる。
void main() {
  // 1行に1文。本文位置は、行ごとに 9 ずつ進む（8文字と改行）
  const sentences = [
    '一番目の文です。',
    '二番目の文です。',
    '三番目の文です。',
    '四番目の文です。',
    '五番目の文です。',
  ];
  final elements = <NovelContentElement>[
    for (final sentence in sentences) ...[PlainText(sentence), NewLine()],
  ];

  late ReadAloudController readAloud;
  late _HeldEngine engine;

  Future<void> pumpReader(
    WidgetTester tester, {
    bool isVertical = false,
    bool hasTapZones = false,
    bool isReadAloudButtonAlwaysVisible = true,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);

    engine = _HeldEngine();
    readAloud = ReadAloudController(
      document: SpeechDocument.fromElements(elements),
      engine: engine,
    );
    addTearDown(readAloud.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(
            () => _ReaderSettings(
              isVertical: isVertical,
              hasTapZones: hasTapZones,
              isReadAloudButtonAlwaysVisible: isReadAloudButtonAlwaysVisible,
            ),
          ),
          localLibraryStoreProvider.overrideWith(
            (ref) async => _MemoryStore(),
          ),
        ],
        child: MaterialApp(
          home: LocalTextReaderPage(
            title: 'テストの本',
            elements: elements,
            workId: 'work-1',
            sharedReadAloud: readAloud,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // 第 [index] 文から読み上げを始める
  Future<void> startAt(WidgetTester tester, int index) async {
    unawaited(readAloud.playFrom(index));
    await tester.pumpAndSettle();
    expect(readAloud.isPlaying, isTrue);
    expect(readAloud.index, index);
  }

  // 続けて2回たたく
  Future<void> doubleTapAt(WidgetTester tester, Offset position) async {
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(position);
    await tester.pumpAndSettle();
  }

  // 読書位置の保存（1秒後）などを流し切る
  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 4));

  // 操作バーが出ているか（出始め・消えかけの途中も、出ているに数える）
  bool controlsShown(WidgetTester tester) =>
      find.byType(AppBar).evaluate().isNotEmpty;

  group('読み上げボタン', () {
    testWidgets('押すとすぐ読み始め、本文の枠は動かない', (tester) async {
      await pumpReader(tester, isVertical: true);
      final before = tester.getRect(find.byType(TategakiText));
      // 本文は、ボタンの上で終わっている
      expect(
        before.bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byType(ReadAloudStartButton)).top,
        ),
      );

      await tester.tap(find.text('読み上げ'));
      await tester.pumpAndSettle();

      expect(readAloud.isPlaying, isTrue);
      expect(engine.spoken, [sentences[0]]);
      expect(find.byType(ReadAloudStartButton), findsNothing);
      expect(tester.getRect(find.byType(TategakiText)), before);
      await drain(tester);
    });

    testWidgets('長く押すと、どこから読むかを選べる', (tester) async {
      await pumpReader(tester);
      await tester.longPress(find.text('読み上げ'));
      await tester.pumpAndSettle();

      expect(find.text('どこから読み上げますか？'), findsOneWidget);
      expect(engine.spoken, isEmpty);
      await drain(tester);
    });

    testWidgets('設定で消すと、ボタンの場所も取らない', (tester) async {
      await pumpReader(
        tester,
        isVertical: true,
        isReadAloudButtonAlwaysVisible: false,
      );

      expect(find.byType(ReadAloudStartButton), findsNothing);
      expect(
        tester.getRect(find.byType(TategakiText)).bottom,
        greaterThan(750),
      );
      await drain(tester);
    });
  });

  group('横書き', () {
    // 横書きの第 [line] 行（0 から数える）の、3文字目の場所
    Offset onLine(WidgetTester tester, int line) =>
        tester.getRect(find.byType(NovelContentView)).topLeft +
        Offset(50, line * 30 + 15);

    testWidgets('読み上げ中に文を2回たたくと、その文から読み上げる', (tester) async {
      await pumpReader(tester);
      await startAt(tester, 0);

      await doubleTapAt(tester, onLine(tester, 3));

      expect(readAloud.index, 3);
      expect(readAloud.isPlaying, isTrue);
      expect(engine.spoken.last, sentences[3]);
      // 読んでいる文の色も、たたいた文へ移る
      final view = tester.widget<NovelContentView>(
        find.byType(NovelContentView),
      );
      expect(view.highlight?.range.start, 27);
      await drain(tester);
    });

    testWidgets('前の文へも戻れる', (tester) async {
      await pumpReader(tester);
      await startAt(tester, 4);

      await doubleTapAt(tester, onLine(tester, 1));

      expect(readAloud.index, 1);
      expect(engine.spoken.last, sentences[1]);
      await drain(tester);
    });

    testWidgets('2回たたいても、操作バーは出ない', (tester) async {
      await pumpReader(tester);
      await startAt(tester, 0);

      await doubleTapAt(tester, onLine(tester, 2));
      await tester.pump(const Duration(seconds: 1));

      expect(controlsShown(tester), isFalse);
      await drain(tester);
    });

    testWidgets('ページボタンの上の文でも、2回たたけばその文へ移る', (tester) async {
      await pumpReader(tester, hasTapZones: true);
      await startAt(tester, 0);
      final position = onLine(tester, 2);

      // そこがページボタンの上であること: 1回のタップでは、操作バーが出ない
      await tester.tapAt(position);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(controlsShown(tester), isFalse);
      expect(readAloud.index, 0);

      await doubleTapAt(tester, position);

      expect(readAloud.index, 2);
      await drain(tester);
    });

    testWidgets('一時停止中でも、たたいた文から読み始める', (tester) async {
      await pumpReader(tester);
      await startAt(tester, 0);
      unawaited(readAloud.pause());
      await tester.pumpAndSettle();
      expect(readAloud.status, ReadAloudStatus.paused);

      await doubleTapAt(tester, onLine(tester, 2));

      expect(readAloud.index, 2);
      expect(readAloud.isPlaying, isTrue);
      expect(engine.spoken.last, sentences[2]);
      await drain(tester);
    });

    testWidgets('文字の無い所を2回たたいても、読み上げは動かない', (tester) async {
      await pumpReader(tester);
      await startAt(tester, 1);
      final spokenBefore = engine.spoken.length;
      final text = tester.getRect(find.byType(NovelContentView));

      // 本文の終わりより下
      await doubleTapAt(tester, text.bottomLeft + const Offset(50, 80));

      expect(readAloud.index, 1);
      expect(engine.spoken, hasLength(spokenBefore));
      // 操作バーも出さない（2回のタップは、ここで使い切る）
      expect(controlsShown(tester), isFalse);
      await drain(tester);
    });

    testWidgets('読み上げ中の1回のタップは、0.3 秒たってから操作バーを出す', (tester) async {
      await pumpReader(tester);
      await startAt(tester, 0);

      await tester.tapAt(onLine(tester, 2));
      await tester.pump(const Duration(milliseconds: 250));
      expect(controlsShown(tester), isFalse);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(controlsShown(tester), isTrue);
      expect(readAloud.index, 0);
      await drain(tester);
    });

    testWidgets('読み上げていないときは、今までどおり（待たずに働き、読み上げは始まらない）', (tester) async {
      await pumpReader(tester);
      final position = onLine(tester, 2);

      await tester.tapAt(position);
      await tester.pump();
      // 1回目で、すぐ操作バーが出始める
      expect(controlsShown(tester), isTrue);

      await tester.tapAt(position);
      await tester.pumpAndSettle();

      expect(controlsShown(tester), isFalse);
      expect(readAloud.status, ReadAloudStatus.stopped);
      expect(engine.spoken, isEmpty);
      await drain(tester);
    });
  });

  group('縦書き', () {
    testWidgets('読み上げ中に行を2回たたくと、その行の文から読み上げる', (tester) async {
      await pumpReader(tester, isVertical: true);
      await startAt(tester, 0);
      final text = tester.getRect(find.byType(TategakiText));

      // 1行が1列。列の幅は、文字の大きさ 20 × 行の高さ 1.5。右から4列目をたたく
      await doubleTapAt(tester, text.topRight + const Offset(-105, 50));

      expect(readAloud.index, 3);
      expect(engine.spoken.last, sentences[3]);
      await drain(tester);
    });

    testWidgets('列の無い所を2回たたいても、読み上げは動かない', (tester) async {
      await pumpReader(tester, isVertical: true);
      await startAt(tester, 2);
      final text = tester.getRect(find.byType(TategakiText));

      // 5列（150）で終わる本文の、さらに左
      await doubleTapAt(tester, text.topRight + const Offset(-250, 50));

      expect(readAloud.index, 2);
      await drain(tester);
    });
  });
}
