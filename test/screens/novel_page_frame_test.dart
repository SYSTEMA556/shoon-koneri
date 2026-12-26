import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mockito/mockito.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/bookmarks/web_pins.dart';
import 'package:novelty/models/episode.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/repositories/novel_repository.dart';
import 'package:novelty/screens/novel_page.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';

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
    tapZoneEnabled: true,
  );
}

/// Web 小説の読書画面の枠（端末のバー・話の並び・余白）を確かめる。
void main() {
  const workId = 'n0001';
  const novelInfo = NovelInfo(
    ncode: workId,
    title: 'テスト小説',
    writer: 'テスト作者',
    novelType: 1,
    generalAllNo: 5,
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
  });

  Future<void> pumpReader(
    WidgetTester tester, {
    bool isVertical = false,
    bool isPageFlip = false,
    int episode = 2,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          novelRepositoryProvider.overrideWithValue(repository),
          settingsProvider.overrideWith(
            () => _Settings(isVertical: isVertical, isPageFlip: isPageFlip),
          ),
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

  group('端末のバー', () {
    // 横書きは左右、縦書きは上下が、話を切り替える向き
    for (final (name, isVertical, isPageFlip, toNext) in [
      ('横書き', false, false, const Offset(-1, 0)),
      ('縦書き・ページ送り', true, true, const Offset(0, -1)),
      ('縦書き・スクロール', true, false, const Offset(0, -1)),
    ]) {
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

        await tester.dragFrom(const Offset(200, 500), toNext * 400);
        await tester.pumpAndSettle();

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

    testWidgets('画面を閉じたら、出す', (tester) async {
      await pumpReader(tester);
      expect(barRequests, ['隠す']);

      Navigator.of(tester.element(find.byType(NovelPage))).pop();
      await tester.pumpAndSettle();

      expect(barRequests, ['隠す', '出す']);
    });
  });
}
