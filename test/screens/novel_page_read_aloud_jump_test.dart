import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mockito/mockito.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/bookmarks/web_pins.dart';
import 'package:novelty/models/episode.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar.dart';
import 'package:novelty/repositories/novel_repository.dart';
import 'package:novelty/screens/novel_page.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content_view.dart';

import 'novel_page_test.mocks.dart';

class _Settings extends Settings {
  @override
  Future<AppSettings> build() async => const AppSettings(
    fontSize: 20,
    isVertical: false,
    themeMode: ThemeMode.system,
    lineHeight: 1.5,
    isIncognito: false,
    isPageFlip: false,
    isRubyEnabled: false,
    isReadAloudButtonAlwaysVisible: false,
    // 場面ごとに速さを変えない（どの文も、選んだ速さのまま読む）
    ttsActing: 0,
  );
}

/// Web 小説の読書画面で、読み上げ中に本文を2回たたくと、その文へ読み上げが
/// 移ることを確かめる。
void main() {
  const workId = 'n0001';
  const tts = MethodChannel('flutter_tts');
  const novelInfo = NovelInfo(
    ncode: workId,
    title: 'テスト小説',
    writer: 'テスト作者',
    novelType: 1,
    generalAllNo: 5,
  );
  // 1行に1文。本文位置は、行ごとに 9 ずつ進む（8文字と改行）
  const sentences = [
    '一番目の文です。',
    '二番目の文です。',
    '三番目の文です。',
    '四番目の文です。',
    '五番目の文です。',
    '六番目の文です。',
    '七番目の文です。',
    '八番目の文です。',
  ];
  final content = <NovelContentElement>[
    for (final sentence in sentences) ...[PlainText(sentence), NewLine()],
  ];

  // 端末の音声合成に読ませた文（止められるまで、読み終わらない）
  final spoken = <String>[];
  // 端末の音声合成に頼んだ速さ（ふだんの速さ 1.0倍 が 0.5）
  final rates = <double>[];
  Completer<Object?>? speaking;
  late MockNovelRepository repository;

  setUp(() {
    spoken.clear();
    rates.clear();
    speaking = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(SystemChannels.platform, (_) async => null)
          ..setMockMethodCallHandler(tts, (call) {
            switch (call.method) {
              case 'speak':
                spoken.add(call.arguments as String);
                return (speaking = Completer<Object?>()).future;
              case 'setSpeechRate':
                rates.add((call.arguments as num).toDouble());
                return Future.value(1);
              case 'stop':
                final current = speaking;
                speaking = null;
                if (current != null && !current.isCompleted) {
                  current.complete(1);
                }
                return Future.value(1);
              case 'getVoices':
                return Future.value(<Object?>[]);
              case 'getDefaultVoice':
                return Future.value();
              default:
                return Future.value(1);
            }
          });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(SystemChannels.platform, null)
        ..setMockMethodCallHandler(tts, null);
    });
    repository = MockNovelRepository();
    when(
      repository.addToHistory(
        source: anyNamed('source'),
        workId: anyNamed('workId'),
        title: anyNamed('title'),
        writer: anyNamed('writer'),
        lastEpisode: anyNamed('lastEpisode'),
      ),
    ).thenAnswer((_) async {});
    when(repository.dispose()).thenReturn(null);
    // しおりの保存先は使わない（読めなければ空、書けなければ状態だけ持つ）
    WebPinsNotifier.fileOf = () async => throw StateError('テストでは保存しない');
  });

  tearDown(resetMockitoState);

  Future<void> pumpReader(WidgetTester tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          novelRepositoryProvider.overrideWithValue(repository),
          settingsProvider.overrideWith(_Settings.new),
          novelInfoWithCacheProvider.overrideWith(
            (ref, args) => Stream.value(novelInfo),
          ),
          episodeListProvider.overrideWith(
            (ref, args) => Stream.value(<Episode>[]),
          ),
          novelContentProvider.overrideWith(
            (
              ref,
              ({
                NovelSource source,
                String workId,
                int episode,
                String? revised,
              })
              arg,
            ) async => content,
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NovelPage(
                        source: NovelSource.narou,
                        workId: workId,
                        episode: 2,
                      ),
                    ),
                  ),
                  child: const Text('開く'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
  }

  // 今見えている話の本文
  Finder visibleText() => find
      .byWidgetPredicate(
        (widget) => widget is NovelContentView,
      )
      .hitTestable();

  // 今見えている話の、第 [line] 行（0 から数える）の3文字目の場所
  Offset onLine(WidgetTester tester, int line) =>
      tester.getRect(visibleText()).topLeft + Offset(50, line * 30 + 15);

  // 色を付けている文の先頭（本文位置）。話ごとに並べる（付けていなければ null）
  List<int?> highlights(WidgetTester tester) => [
    for (final view in tester.widgetList<NovelContentView>(
      find.byType(NovelContentView, skipOffstage: false),
    ))
      view.highlight?.range.start,
  ];

  // 端末の機能の呼び出しの返事（テストの時計では進まず、実時間で返る）と、
  // 画面の動きを流し切る
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  // 操作バーを出し、読み上げボタンから「この話の最初から」で読み始める
  Future<void> startReadAloud(WidgetTester tester) async {
    if (find.byTooltip('読み上げ').evaluate().isEmpty) {
      await tester.tapAt(const Offset(200, 600));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('読み上げ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('この話の最初から'));
    await settle(tester);
    expect(spoken.last, sentences[0]);
  }

  // 下の再生バーから再生中の画面を開き、読む速さを [label] に変えて、閉じる
  Future<void> chooseSpeed(WidgetTester tester, String label) async {
    await tester.tap(
      find
          .descendant(
            of: find.byType(ReadAloudBar),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await settle(tester);
    await tester.tap(find.byTooltip('読む速さ'));
    await settle(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, label));
    await settle(tester);
    // 速さを選ぶ画面と、再生中の画面を閉じる
    tester.state<NavigatorState>(find.byType(Navigator))
      ..pop()
      ..pop();
    await settle(tester);
  }

  // 続けて2回たたく
  Future<void> doubleTapAt(WidgetTester tester, Offset position) async {
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(position);
    await settle(tester);
  }

  // 読書画面を閉じて読み上げを止め、残った待ち（読書位置の保存など）を流し切る
  Future<void> finish(WidgetTester tester) async {
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(tester);
    await tester.pump(const Duration(seconds: 4));
  }

  testWidgets('読み上げ中に文を2回たたくと、その文から読み上げる', (tester) async {
    await pumpReader(tester);
    await startReadAloud(tester);
    expect(highlights(tester).whereType<int>(), [0]);

    await doubleTapAt(tester, onLine(tester, 5));

    expect(spoken.last, sentences[5]);
    expect(highlights(tester).whereType<int>(), [45]);
    await finish(tester);
  });

  testWidgets('別の話を見ているときは、その話の、たたいた文から読み始める', (tester) async {
    await pumpReader(tester);
    await startReadAloud(tester);
    final readingBefore = tester.getRect(visibleText());

    // 次の話へ送る（横書きは、左へ払う）
    await tester.dragFrom(const Offset(350, 600), const Offset(-300, 0));
    await tester.pumpAndSettle();
    // 読み上げている話は画面の外へ出て、色の付いた文は見えていない
    expect(
      tester.widget<NovelContentView>(visibleText()).highlight?.range.start,
      isNull,
    );
    expect(tester.getRect(visibleText()), readingBefore);

    await doubleTapAt(tester, onLine(tester, 6));

    // 見ている話の、たたいた文に色が付き、そこから読んでいる
    expect(spoken.last, sentences[6]);
    expect(
      tester.widget<NovelContentView>(visibleText()).highlight?.range.start,
      54,
    );
    expect(highlights(tester).whereType<int>(), [54]);
    await finish(tester);
  });

  group('再生中の画面で変えた速さ（この作品を読んでいる間だけの速さ）', () {
    testWidgets('同じ話の中では、次の文から変えた速さで読む', (tester) async {
      await pumpReader(tester);
      await startReadAloud(tester);
      expect(rates.last, 0.5);

      await chooseSpeed(tester, '1.5倍');
      await doubleTapAt(tester, onLine(tester, 3));

      expect(spoken.last, sentences[3]);
      expect(rates.last, 0.75);
      await finish(tester);
    });

    testWidgets('別の話の文を2回たたいて読み始めても、変えた速さのまま', (tester) async {
      await pumpReader(tester);
      await startReadAloud(tester);
      await chooseSpeed(tester, '1.5倍');

      // 次の話へ送って、その話の文を2回たたく
      await tester.dragFrom(const Offset(350, 600), const Offset(-300, 0));
      await tester.pumpAndSettle();
      await doubleTapAt(tester, onLine(tester, 6));

      expect(spoken.last, sentences[6]);
      expect(rates.last, 0.75);
      await finish(tester);
    });

    testWidgets('1話を読み終えて次の話へ進んでも、変えた速さのまま', (tester) async {
      await pumpReader(tester);
      await startReadAloud(tester);
      await chooseSpeed(tester, '1.5倍');
      // 最後の文へ移り、読み終える
      await doubleTapAt(tester, onLine(tester, 7));
      expect(spoken.last, sentences[7]);
      final spokenBefore = spoken.length;

      speaking!.complete(1);
      await settle(tester);

      // 次の話を読み始めている
      expect(spoken.length, greaterThan(spokenBefore));
      expect(rates.last, 0.75);
      await finish(tester);
    });

    testWidgets('自分で読み上げを終えたあとに読み直すと、ふだんの速さに戻る', (tester) async {
      await pumpReader(tester);
      await startReadAloud(tester);
      await chooseSpeed(tester, '1.5倍');
      await doubleTapAt(tester, onLine(tester, 3));
      expect(rates.last, 0.75);

      await tester.tap(find.byTooltip('読み上げを終える'));
      await settle(tester);
      await startReadAloud(tester);

      expect(rates.last, 0.5);
      await finish(tester);
    });
  });

  testWidgets('読み上げていないときは、今までどおり（待たずに働き、読み上げは始まらない）', (tester) async {
    await pumpReader(tester);

    await tester.tapAt(const Offset(200, 600));
    await tester.pump();
    // 1回目で、すぐ操作バーが出始める
    expect(find.byType(AppBar), findsOneWidget);

    await tester.tapAt(const Offset(200, 600));
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsNothing);
    expect(spoken, isEmpty);
    await finish(tester);
  });
}
