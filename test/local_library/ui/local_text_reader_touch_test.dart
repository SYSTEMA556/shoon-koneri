import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/ui/local_text_reader_page.dart';
import 'package:novelty/utils/settings_provider.dart';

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

/// ファイルに触らない保存先。
class _MemoryStore extends LocalLibraryStore {
  _MemoryStore() : super(Directory.systemTemp);

  @override
  Future<Map<String, ReadingPosition>> loadPositions() async => {};

  @override
  Future<void> savePositions(Map<String, ReadingPosition> positions) async {}
}

/// 手持ちの本の読書画面で、指の操作が何になるかを確かめる。
void main() {
  const workId = 'work-1';
  final longContent = <NovelContentElement>[
    PlainText(List.filled(180, '春の図書室で新しい本を読んでいた。').join()),
  ];

  // 画面の左端・右端・中央（ページボタンは左右 30% ずつ）
  const leftEdge = Offset(20, 300);
  const rightEdge = Offset(380, 300);
  const center = Offset(200, 300);

  Future<void> pumpReader(WidgetTester tester, {bool tapZones = true}) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(
            () => _PagedSettings(tapZones: tapZones),
          ),
          localLibraryStoreProvider.overrideWith(
            (ref) async => _MemoryStore(),
          ),
        ],
        child: MaterialApp(
          home: LocalTextReaderPage(
            title: 'テストの本',
            elements: longContent,
            workId: workId,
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

  List<PinnedBookmark> pinsOf(WidgetTester tester) =>
      ProviderScope.containerOf(
        tester.element(find.byType(LocalTextReaderPage)),
      ).read(readingPositionsProvider).value?[workId]?.pins ??
      const [];

  // 読書位置の保存（1秒後）と、しおりの知らせ（3秒）を流し切る
  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 4));

  group('ページボタン', () {
    testWidgets('左端を押すと次のページ、右端を押すと前のページ', (tester) async {
      await pumpReader(tester);
      expect(currentPage(tester), 1);

      await tester.tapAt(leftEdge);
      await tester.pumpAndSettle();
      expect(currentPage(tester), 2);

      await tester.tapAt(rightEdge);
      await tester.pumpAndSettle();
      expect(currentPage(tester), 1);
      await drain(tester);
    });

    testWidgets('中央を押すと操作バーが出て、ページは動かない', (tester) async {
      await pumpReader(tester);
      expect(find.byType(AppBar), findsNothing);

      await tester.tapAt(center);
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      expect(currentPage(tester), 1);
      await drain(tester);
    });

    testWidgets('無効なら、左端を押しても操作バーが出るだけ', (tester) async {
      await pumpReader(tester, tapZones: false);

      await tester.tapAt(leftEdge);
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      expect(currentPage(tester), 1);
      await drain(tester);
    });
  });

  group('長押し', () {
    testWidgets('動かさずに押し続けて離すと、しおりが挟まる', (tester) async {
      await pumpReader(tester);
      expect(pinsOf(tester), isEmpty);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up(timeStamp: const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(pinsOf(tester), hasLength(1));
      // 操作バーは出ない（タップとしては扱わない）
      expect(find.byType(AppBar), findsNothing);
      await drain(tester);
    });
  });

  group('ページボタンの連打', () {
    testWidgets('めくれている途中にもう一度押すと、押した回数ぶん進む', (tester) async {
      await pumpReader(tester);

      await tester.tapAt(leftEdge);
      // めくる動きは最初のフレームから始まるので、始めてから 60ms 進める
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(leftEdge);
      await tester.pumpAndSettle();

      expect(currentPage(tester), 3);
      expect(find.byType(AppBar), findsNothing);
      await drain(tester);
    });
  });

  group('長押し（離したときに挟む）', () {
    testWidgets('押している間は挟まらず、離したときに挟まる', (tester) async {
      await pumpReader(tester);

      final gesture = await tester.createGesture();
      await gesture.down(center);
      await tester.pump(const Duration(milliseconds: 600));
      expect(pinsOf(tester), isEmpty);

      await gesture.up(timeStamp: const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(pinsOf(tester), hasLength(1));
      await drain(tester);
    });

    testWidgets('押してから動かしたら、しおりは挟まらずページがめくれる', (tester) async {
      await pumpReader(tester);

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
      await drain(tester);
    });
  });

  group('どの部品も受け取らない動き', () {
    testWidgets('マウスで横にドラッグすると、動かした向きにページが送られる', (tester) async {
      await pumpReader(tester, tapZones: false);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: center);
      await mouse.down(center);
      await mouse.moveBy(const Offset(80, 0));
      await mouse.up();
      await mouse.removePointer();
      await tester.pumpAndSettle();

      expect(currentPage(tester), 2);
      expect(find.byType(AppBar), findsNothing);
      await drain(tester);
    });

    testWidgets('縦に動かしても（本文の進む向きではないので）何も起きない', (tester) async {
      await pumpReader(tester, tapZones: false);

      await tester.dragFrom(center, const Offset(0, -60));
      await tester.pumpAndSettle();

      expect(currentPage(tester), 1);
      expect(find.byType(AppBar), findsNothing);
      await drain(tester);
    });
  });
}
