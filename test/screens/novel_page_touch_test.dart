import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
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
import 'package:novelty/widgets/gesture_shield.dart';

import 'novel_page_test.mocks.dart';

/// 縦書き・ページ送りの設定。
class _PagedSettings extends Settings {
  _PagedSettings({required this.tapZones});

  final bool tapZones;

  @override
  Future<AppSettings> build() async => AppSettings(
    fontSize: 16,
    isVertical: true,
    themeMode: ThemeMode.system,
    lineHeight: 1.5,
    isIncognito: false,
    isPageFlip: true,
    isRubyEnabled: true,
    isReadAloudButtonAlwaysVisible: false,
    tapZoneEnabled: tapZones,
  );
}

/// Web 小説の読書画面で、指の操作が何になるかを確かめる。
void main() {
  const workId = 'n0001';
  const novelInfo = NovelInfo(
    ncode: workId,
    title: 'テスト小説',
    writer: 'テスト作者',
    novelType: 1,
    generalAllNo: 3,
  );
  // 何ページにもなる長さの本文と、1ページに収まる本文
  final longContent = <NovelContentElement>[
    PlainText(List.filled(180, '春の図書室で新しい本を読んでいた。').join()),
  ];
  final shortContent = <NovelContentElement>[PlainText('短い話。')];

  // 画面の左端・右端・中央（ページボタンは左右 30% ずつ）
  const leftEdge = Offset(20, 300);
  const rightEdge = Offset(380, 300);
  const center = Offset(200, 300);

  late MockNovelRepository repository;

  setUp(() {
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

  Future<void> pumpReader(
    WidgetTester tester, {
    required List<NovelContentElement> content,
    bool tapZones = true,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          novelRepositoryProvider.overrideWithValue(repository),
          settingsProvider.overrideWith(
            () => _PagedSettings(tapZones: tapZones),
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
            ) async => content,
          ),
        ],
        child: const MaterialApp(
          home: NovelPage(
            source: NovelSource.narou,
            workId: workId,
            episode: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // 今のページ（1 から数える）。読んでいる間は位置バーを出さないので、
  // ページ送りの部品から読む
  int currentPage(WidgetTester tester) {
    final pages = tester.widget<PageView>(find.byType(PageView).last);
    return (pages.controller!.page ?? 0).round() + 1;
  }

  List<WebPin> pinsOf(WidgetTester tester) =>
      ProviderScope.containerOf(
        tester.element(find.byType(NovelPage)),
      ).read(webPinsProvider).value ??
      const [];

  group('ページボタン', () {
    testWidgets('左端を押すと次のページ、右端を押すと前のページ', (tester) async {
      await pumpReader(tester, content: longContent);
      expect(currentPage(tester), 1);

      await tester.tapAt(leftEdge);
      await tester.pumpAndSettle();
      expect(currentPage(tester), 2);

      await tester.tapAt(rightEdge);
      await tester.pumpAndSettle();
      expect(currentPage(tester), 1);
    });

    testWidgets('中央を押すと操作バーが出て、ページは動かない', (tester) async {
      await pumpReader(tester, content: longContent);

      await tester.tapAt(center);
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      expect(currentPage(tester), 1);
    });

    testWidgets('無効なら、左端を押しても操作バーが出るだけ', (tester) async {
      await pumpReader(tester, content: longContent, tapZones: false);

      await tester.tapAt(leftEdge);
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      expect(currentPage(tester), 1);
    });

    testWidgets('話の最後のページで次へを押すと、次の話へ移る', (tester) async {
      await pumpReader(tester, content: shortContent);

      await tester.tapAt(leftEdge);
      await tester.pumpAndSettle();

      verify(
        repository.addToHistory(
          source: anyNamed('source'),
          workId: anyNamed('workId'),
          title: anyNamed('title'),
          writer: anyNamed('writer'),
          lastEpisode: 2,
        ),
      ).called(1);
    });
  });

  group('長押し', () {
    testWidgets('動かさずに押し続けて離すと、しおりが挟まる', (tester) async {
      await pumpReader(tester, content: longContent);
      expect(pinsOf(tester), isEmpty);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up(timeStamp: const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      final pins = pinsOf(tester);
      expect(pins, hasLength(1));
      expect(pins.single.episode, 1);
      // 操作バーは出ない（タップとしては扱わない）
      expect(find.byType(AppBar), findsNothing);
      // しおりの知らせ（3秒で消える）を流し切る
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('ページボタンの連打', () {
    testWidgets('めくれている途中にもう一度押すと、押した回数ぶん進む', (tester) async {
      await pumpReader(tester, content: longContent);

      await tester.tapAt(leftEdge);
      // めくる動きは最初のフレームから始まるので、始めてから 60ms 進める
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(leftEdge);
      await tester.pumpAndSettle();

      expect(currentPage(tester), 3);
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('進んでいる途中に戻るを押すと、元のページへ戻る', (tester) async {
      await pumpReader(tester, content: longContent);

      await tester.tapAt(leftEdge);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(rightEdge);
      await tester.pumpAndSettle();

      expect(currentPage(tester), 1);
    });
  });

  group('長押し（離したときに挟む）', () {
    testWidgets('押している間は挟まらず、離したときに挟まる', (tester) async {
      await pumpReader(tester, content: longContent);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      expect(pinsOf(tester), isEmpty);

      await gesture.up(timeStamp: const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(pinsOf(tester), hasLength(1));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('押してから動かしたら、しおりは挟まらずページがめくれる', (tester) async {
      await pumpReader(tester, content: longContent);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      // 縦書きは、指を右へ動かすと次のページが出てくる
      await gesture.moveBy(
        const Offset(30, 0),
        timeStamp: const Duration(milliseconds: 650),
      );
      await gesture.moveBy(
        const Offset(220, 0),
        timeStamp: const Duration(milliseconds: 700),
      );
      await gesture.up(timeStamp: const Duration(milliseconds: 750));
      await tester.pumpAndSettle();

      expect(pinsOf(tester), isEmpty);
      expect(currentPage(tester), 2);
    });
  });

  group('どの部品も受け取らない動き', () {
    testWidgets('マウスで横にドラッグすると、動かした向きにページが送られる', (tester) async {
      await pumpReader(tester, content: longContent, tapZones: false);

      Future<void> mouseDrag(Offset by) async {
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: center);
        await mouse.down(center);
        await mouse.moveBy(by);
        await mouse.up();
        await mouse.removePointer();
        await tester.pumpAndSettle();
      }

      await mouseDrag(const Offset(80, 0));
      expect(currentPage(tester), 2);

      await mouseDrag(const Offset(-80, 0));
      expect(currentPage(tester), 1);
      // ドラッグでは操作バーは出ない
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('下端のシールドの上で横に動かしても、ページが送られる', (tester) async {
      await pumpReader(tester, content: longContent, tapZones: false);

      await tester.dragFrom(
        tester.getCenter(find.byType(GestureShield)),
        const Offset(60, 0),
      );
      await tester.pumpAndSettle();

      expect(currentPage(tester), 2);
    });
  });

  group('動いている本文を止めるタッチ', () {
    testWidgets('指でめくっている途中に触れても、操作バーは出ない', (tester) async {
      await pumpReader(tester, content: longContent, tapZones: false);

      await tester.flingFrom(center, const Offset(150, 0), 800);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(center);
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsNothing);

      // 止まってからのタップでは出る
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
    });
  });
}
