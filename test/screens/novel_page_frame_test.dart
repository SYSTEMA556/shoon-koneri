import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mockito/mockito.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/bookmarks/web_pins.dart';
import 'package:novelty/models/episode.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/reader/reader_position_bar.dart';
import 'package:novelty/repositories/novel_repository.dart';
import 'package:novelty/screens/novel_page.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content.dart';
import 'package:novelty/widgets/novel_content_view.dart';

import 'novel_page_test.mocks.dart';

class _Settings extends Settings {
  _Settings({required this.isVertical, required this.isPageFlip});

  final bool isVertical;
  final bool isPageFlip;

  @override
  Future<AppSettings> build() async => AppSettings(
    fontSize: 16,
    isVertical: isVertical,
    themeMode: ThemeMode.system,
    lineHeight: 1.5,
    isIncognito: false,
    isPageFlip: isPageFlip,
    isRubyEnabled: true,
    isReadAloudButtonAlwaysVisible: false,
    tapZoneEnabled: true,
  );
}

// 表示の3通り。横書きは左右、縦書きは上下が、話を切り替える向き
const _modes = [
  ('横書き', false, false, Offset(-1, 0)),
  ('縦書き・ページ送り', true, true, Offset(0, -1)),
  ('縦書き・スクロール', true, false, Offset(0, -1)),
];

/// Web 小説の読書画面の枠（端末のバー・話の並び・余白）を確かめる。
void main() {
  const workId = 'n0001';
  NovelInfo novelInfoOf(int totalEpisodes) => NovelInfo(
    ncode: workId,
    title: 'テスト小説',
    writer: 'テスト作者',
    novelType: 1,
    generalAllNo: totalEpisodes,
  );
  final longContent = <NovelContentElement>[
    PlainText(List.filled(180, '春の図書室で新しい本を読んでいた。').join()),
  ];

  // 端末へ頼んだ表示モード（隠す・出す）を、順に記録する
  final barRequests = <String>[];
  late MockNovelRepository repository;

  setUp(() {
    barRequests.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
            barRequests.add(
              call.arguments == 'SystemUiMode.immersiveSticky' ? '隠す' : '出す',
            );
          }
          return null;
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

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    // 確かめの途中で落ちても、次のテストに持ち越さない
    resetMockitoState();
  });

  Future<void> pumpReader(
    WidgetTester tester, {
    bool isVertical = false,
    bool isPageFlip = false,
    int episode = 2,
    int totalEpisodes = 5,
    FakeViewPadding insets = FakeViewPadding.zero,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.padding = insets;
    tester.view.viewPadding = insets;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          novelRepositoryProvider.overrideWithValue(repository),
          settingsProvider.overrideWith(
            () => _Settings(isVertical: isVertical, isPageFlip: isPageFlip),
          ),
          novelInfoWithCacheProvider.overrideWith(
            (ref, args) => Stream.value(novelInfoOf(totalEpisodes)),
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
            ) async => longContent,
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NovelPage(
                        source: NovelSource.narou,
                        workId: workId,
                        episode: episode,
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

  // 読書位置の保存（1秒後）を流し切る
  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 4));

  // 話を並べている枠の、送る向きの長さ
  double extentOf(WidgetTester tester, Offset toNext) {
    final size = tester.getSize(find.byType(PageView).first);
    return toNext.dx != 0 ? size.width : size.height;
  }

  // 次の話へ送る（枠の半分より長く動かして離す）
  Future<void> swipeToNextEpisode(WidgetTester tester, Offset toNext) async {
    final extent = extentOf(tester, toNext);
    await tester.dragFrom(
      const Offset(200, 400) - toNext * (extent * 0.35),
      toNext * (extent * 0.7),
    );
    await tester.pumpAndSettle();
  }

  // 端末から届く余白を変える（端末のバーが出入りしたとき）
  Future<void> deviceInsets(WidgetTester tester, FakeViewPadding insets) async {
    tester.view.padding = insets;
    tester.view.viewPadding = insets;
    await tester.pumpAndSettle();
  }

  group('端末のバー', () {
    for (final (name, isVertical, isPageFlip, toNext) in _modes) {
      testWidgets('$name: 話を切り替える向きに動かして離しても、隠したまま', (tester) async {
        await pumpReader(
          tester,
          isVertical: isVertical,
          isPageFlip: isPageFlip,
        );
        expect(barRequests, ['隠す']);

        // 隣の話が見えるまで動かし、離して元の話に戻る
        final gesture = await tester.startGesture(const Offset(200, 400));
        await gesture.moveBy(toNext * 30);
        await gesture.moveBy(toNext * 120);
        await tester.pump();
        expect(barRequests, ['隠す']);
        await gesture.up();
        await tester.pumpAndSettle();

        expect(barRequests, ['隠す']);
        await drain(tester);
      });

      testWidgets('$name: 次の話へ移っても、隠したまま', (tester) async {
        await pumpReader(
          tester,
          isVertical: isVertical,
          isPageFlip: isPageFlip,
        );

        await swipeToNextEpisode(tester, toNext);

        // 履歴が第3話に進んでいるので、話は切り替わっている
        verify(
          repository.addToHistory(
            source: anyNamed('source'),
            workId: anyNamed('workId'),
            title: anyNamed('title'),
            writer: anyNamed('writer'),
            lastEpisode: 3,
          ),
        ).called(1);
        expect(barRequests, ['隠す']);
        await drain(tester);
      });
    }

    testWidgets('操作バーを出すと端末のバーも出し、隠すとまた隠す', (tester) async {
      await pumpReader(tester);
      expect(barRequests, ['隠す']);

      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(barRequests, ['隠す', '出す']);

      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);
      expect(barRequests, ['隠す', '出す', '隠す']);
      await drain(tester);
    });

    testWidgets('操作バーを出したまま閉じても、頼み直さない', (tester) async {
      await pumpReader(tester);
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(barRequests, ['隠す', '出す']);

      Navigator.of(tester.element(find.byType(NovelPage))).pop();
      await tester.pumpAndSettle();

      expect(barRequests, ['隠す', '出す']);
    });

    testWidgets('画面を閉じたら、出す', (tester) async {
      await pumpReader(tester);
      expect(barRequests, ['隠す']);

      Navigator.of(tester.element(find.byType(NovelPage))).pop();
      await tester.pumpAndSettle();

      expect(barRequests, ['隠す', '出す']);
    });
  });

  // 第 episode 話の本文
  Finder bodyOf(int episode) => find.byWidgetPredicate(
    (widget) => widget is NovelContentBody && widget.episode == episode,
  );

  // 履歴に記録された話の番号（順に）
  List<int> historyEpisodes() => verify(
    repository.addToHistory(
      source: anyNamed('source'),
      workId: anyNamed('workId'),
      title: anyNamed('title'),
      writer: anyNamed('writer'),
      lastEpisode: captureAnyNamed('lastEpisode'),
    ),
  ).captured.cast<int>();

  group('話の並び', () {
    for (final (name, isVertical, isPageFlip, toNext) in _modes) {
      testWidgets('$name: 次の話へ移っても、移った先の話の本文は作り直されない', (tester) async {
        await pumpReader(
          tester,
          isVertical: isVertical,
          isPageFlip: isPageFlip,
        );
        final extent = extentOf(tester, toNext);

        // 次の話が見えるまで動かす（まだ離さない）
        final gesture = await tester.startGesture(const Offset(200, 400));
        await gesture.moveBy(toNext * 30);
        await gesture.moveBy(toNext * (extent * 0.3));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final arriving = tester.element(bodyOf(3));
        final scrolling = tester.state(
          find.descendant(of: bodyOf(3), matching: find.byType(Scrollable)),
        );

        // 半分を越えるまで動かして離し、次の話へ移る
        await gesture.moveBy(toNext * (extent * 0.4));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(historyEpisodes().last, 3);
        expect(arriving.mounted, isTrue);
        expect(tester.element(bodyOf(3)), same(arriving));
        expect(
          tester.state(
            find.descendant(of: bodyOf(3), matching: find.byType(Scrollable)),
          ),
          same(scrolling),
        );
        await drain(tester);
      });

      testWidgets('$name: 半分を越えても、指を離すまでは話が飛ばない', (tester) async {
        await pumpReader(
          tester,
          isVertical: isVertical,
          isPageFlip: isPageFlip,
        );
        final extent = extentOf(tester, toNext);
        double startOf(int episode) {
          final corner = tester.getTopLeft(bodyOf(episode));
          return toNext.dx != 0 ? corner.dx : corner.dy;
        }

        final before = startOf(2);
        final gesture = await tester.startGesture(const Offset(200, 400));
        await gesture.moveBy(toNext * 30);
        await gesture.moveBy(toNext * (extent * 0.65));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // 今の話は指に付いて動いた所にあり、次の話はまだ入りきっていない
        expect(startOf(2), lessThan(before - extent * 0.6));
        expect(startOf(3), greaterThan(startOf(2) + extent * 0.9));
        expect(startOf(3), greaterThan(before + extent * 0.25));

        await gesture.up();
        await tester.pumpAndSettle();
        await drain(tester);
      });
    }

    testWidgets('開いた話が表示される', (tester) async {
      await pumpReader(tester, episode: 4);

      expect(bodyOf(4), findsOneWidget);
      expect(bodyOf(3), findsNothing);
      expect(bodyOf(5), findsNothing);
      await drain(tester);
    });

    testWidgets('続けて何話も送れて、送るたびに履歴と題が今の話になる', (tester) async {
      await pumpReader(tester, episode: 1);
      clearInteractions(repository);

      for (final expected in [2, 3, 4]) {
        await tester.dragFrom(const Offset(200, 400), const Offset(-300, 0));
        await tester.pumpAndSettle();
        expect(bodyOf(expected), findsOneWidget);
        expect(bodyOf(expected - 1), findsNothing);
      }
      expect(historyEpisodes(), [2, 3, 4]);

      // 操作バーを出すと、今の話の題になっている
      // （同じ題は、話の先頭の余白にも出ている）
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('第4話'),
        ),
        findsOneWidget,
      );
      await drain(tester);
    });

    testWidgets('前の話へ戻っても、戻った先の話の本文は作り直されない', (tester) async {
      await pumpReader(tester, episode: 3);
      final extent = extentOf(tester, const Offset(-1, 0));

      final gesture = await tester.startGesture(const Offset(200, 400));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(Offset(extent * 0.3, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final arriving = tester.element(bodyOf(2));

      await gesture.moveBy(Offset(extent * 0.4, 0));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(historyEpisodes().last, 2);
      expect(tester.element(bodyOf(2)), same(arriving));
      await drain(tester);
    });

    testWidgets('第1話より前へも、最終話より先へも送れない', (tester) async {
      await pumpReader(tester, episode: 1, totalEpisodes: 2);
      clearInteractions(repository);

      await tester.dragFrom(const Offset(200, 400), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(bodyOf(1), findsOneWidget);

      await tester.dragFrom(const Offset(200, 400), const Offset(-300, 0));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(200, 400), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(bodyOf(2), findsOneWidget);
      expect(bodyOf(3), findsNothing);
      expect(historyEpisodes(), [2]);
      await drain(tester);
    });

    testWidgets('1話だけの作品は、どちらへも送れない', (tester) async {
      await pumpReader(tester, episode: 1, totalEpisodes: 1);
      clearInteractions(repository);

      await tester.dragFrom(const Offset(200, 400), const Offset(-300, 0));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(200, 400), const Offset(300, 0));
      await tester.pumpAndSettle();

      expect(bodyOf(1), findsOneWidget);
      expect(bodyOf(2), findsNothing);
      verifyNever(
        repository.addToHistory(
          source: anyNamed('source'),
          workId: anyNamed('workId'),
          title: anyNamed('title'),
          writer: anyNamed('writer'),
          lastEpisode: anyNamed('lastEpisode'),
        ),
      );
      await drain(tester);
    });
  });

  group('余白', () {
    // 端末のバーが出ているとき（状態バー 24・ナビゲーションバー 48）
    const barsShown = FakeViewPadding(top: 24, bottom: 48);

    // 手持ちの本の読書画面（local_text_reader_frame_test.dart）と同じ配置
    testWidgets('読んでいる間は、本文が端末の余白だけを避けて画面いっぱいを使い、位置バーは出さない', (tester) async {
      await pumpReader(
        tester,
        insets: const FakeViewPadding(left: 30, top: 40, right: 20),
      );

      expect(
        tester.getRect(bodyOf(2)),
        const Rect.fromLTRB(30, 40, 380, 800),
      );
      expect(find.byType(ReaderPositionBar), findsNothing);
      await drain(tester);
    });

    testWidgets('操作バーを出すと、位置バーが端末のナビゲーションバーのすぐ上に出る', (tester) async {
      await pumpReader(tester);

      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      // 端末のバーが出てきて、余白が届く
      await deviceInsets(tester, barsShown);

      expect(
        tester.getRect(find.byType(ReaderPositionBar)),
        const Rect.fromLTRB(0, 800 - 48 - 48, 400, 800 - 48),
      );
      expect(
        tester.getRect(find.byType(AppBar)),
        const Rect.fromLTRB(0, 0, 400, 24 + kToolbarHeight),
      );
      await drain(tester);
    });

    testWidgets('横書き: 話の先頭の行は、開いた直後から同じ場所にあり、操作バーを出しても隠れない', (
      tester,
    ) async {
      Finder firstLines() => find.descendant(
        of: bodyOf(2),
        matching: find.byType(NovelContentView),
      );

      // 開いた時点では、端末のバーが出ている
      await pumpReader(tester, insets: barsShown);
      final opened = tester.getRect(firstLines()).top;

      // 端末のバーが隠れても、先頭の行は動かない
      await deviceInsets(tester, FakeViewPadding.zero);
      expect(tester.getRect(firstLines()).top, opened);

      // 操作バーを出す。端末のバーも出てくる
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      await deviceInsets(tester, barsShown);

      expect(tester.getRect(firstLines()).top, opened);
      expect(
        opened,
        greaterThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
      );
      await drain(tester);
    });

    testWidgets('横書き: 操作バーを出していなくても、話の先頭には、その話の題が出ている', (tester) async {
      // 話の先頭の余白に出している題
      Finder headingOf(int episode) => find.descendant(
        of: bodyOf(episode),
        matching: find.text('第$episode話'),
      );

      await pumpReader(tester, insets: barsShown);
      await deviceInsets(tester, FakeViewPadding.zero);
      expect(find.byType(AppBar), findsNothing);
      expect(headingOf(2), findsOneWidget);
      final heading = tester.getRect(headingOf(2));

      // 隣の話が見えてきたら、そこにはその話の題が出ている
      final gesture = await tester.startGesture(const Offset(300, 400));
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-120, 0));
      await tester.pump();
      // 隣の話の本文が読み込まれるのを待つ
      await tester.pump(const Duration(milliseconds: 100));
      expect(headingOf(3), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();

      // 操作バーを出すと、題は操作バーの下に隠れる（操作バーにも同じ題が出る）
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      await deviceInsets(tester, barsShown);
      final bar = tester.getRect(find.byType(AppBar));
      expect(heading.top, greaterThanOrEqualTo(bar.top));
      expect(heading.bottom, lessThanOrEqualTo(bar.bottom));
      await drain(tester);
    });

    testWidgets('端末のバーが出入りしても、本文の枠とページの数は変わらない', (tester) async {
      await pumpReader(tester, isVertical: true, isPageFlip: true);
      final frame = tester.getRect(bodyOf(2));

      // 操作バーを出す。位置バーに、今のページと総ページ数が出る
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      final pages = find.textContaining(RegExp(r'^1 / \d+$'));
      final label = tester.widget<Text>(pages).data;

      // 端末のバーが出てきて、余白が届く
      await deviceInsets(tester, barsShown);
      expect(tester.getRect(bodyOf(2)), frame);
      expect(tester.widget<Text>(pages).data, label);

      // 操作バーを隠す。端末のバーも隠れて、余白が 0 に戻る
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      await deviceInsets(tester, FakeViewPadding.zero);
      expect(tester.getRect(bodyOf(2)), frame);

      // もう一度出しても、ページの数は同じ
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(pages).data, label);
      await drain(tester);
    });
  });
}
