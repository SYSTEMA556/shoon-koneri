import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/ui/local_text_reader_page.dart';
import 'package:novelty/reader/reader_position_bar.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content.dart';

/// 縦書き・ページ送りの設定。
class _PagedSettings extends Settings {
  @override
  Future<AppSettings> build() async => const AppSettings(
    fontSize: 16,
    isVertical: true,
    themeMode: ThemeMode.system,
    lineHeight: 1.5,
    isIncognito: false,
    isPageFlip: true,
    isRubyEnabled: true,
    isReadAloudButtonAlwaysVisible: false,
    tapZoneEnabled: true,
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

/// 手持ちの本の読書画面の枠（端末のバー・余白）を確かめる。
void main() {
  final longContent = <NovelContentElement>[
    PlainText(List.filled(400, '春の図書室で新しい本を読んでいた。').join()),
  ];

  // 端末へ頼んだ表示モード（隠す・出す）を、順に記録する
  final barRequests = <String>[];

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
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pumpReader(
    WidgetTester tester, {
    Key? key,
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
          settingsProvider.overrideWith(_PagedSettings.new),
          localLibraryStoreProvider.overrideWith(
            (ref) async => _MemoryStore(),
          ),
        ],
        child: MaterialApp(
          home: LocalTextReaderPage(
            key: key,
            title: 'テストの本',
            elements: longContent,
            workId: 'work-1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // 読書位置の保存（1秒後）を流し切る
  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 4));

  // 端末から届く余白を変える（端末のバーが出入りしたとき）
  Future<void> deviceInsets(WidgetTester tester, FakeViewPadding insets) async {
    tester.view.padding = insets;
    tester.view.viewPadding = insets;
    await tester.pumpAndSettle();
  }

  group('端末のバー', () {
    testWidgets('設定の読み込みがあとから終わっても、隠したまま', (tester) async {
      // 開いた時点では設定がまだ読み込み中で、あとから届く
      await pumpReader(tester);

      expect(barRequests, ['隠す']);
      await drain(tester);
    });

    testWidgets('ページを送っても、隠したまま', (tester) async {
      await pumpReader(tester);

      await tester.tapAt(const Offset(20, 300));
      await tester.pumpAndSettle();

      expect(barRequests, ['隠す']);
      await drain(tester);
    });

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

    testWidgets('別の作品に入れ替わっても、隠したまま', (tester) async {
      await pumpReader(tester, key: const ValueKey('a'));
      await pumpReader(tester, key: const ValueKey('b'));

      expect(barRequests, ['隠す']);
      await drain(tester);
    });
  });

  group('余白', () {
    // 端末のバーが出ているとき（状態バー 24・ナビゲーションバー 48）
    const barsShown = FakeViewPadding(top: 24, bottom: 48);

    // Web 小説の読書画面（novel_page_frame_test.dart）と同じ配置
    testWidgets('読んでいる間は、本文が端末の余白だけを避けて画面いっぱいを使い、位置バーは出さない', (tester) async {
      await pumpReader(
        tester,
        insets: const FakeViewPadding(left: 30, top: 40, right: 20),
      );

      expect(
        tester.getRect(find.byType(NovelContentBody)),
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

    testWidgets('話の先頭の余白に出す題として、本の題を本文へ渡す', (tester) async {
      await pumpReader(tester);

      expect(
        tester.widget<NovelContentBody>(find.byType(NovelContentBody)).heading,
        'テストの本',
      );
      await drain(tester);
    });

    testWidgets('端末のバーが出入りしても、本文の枠とページの数は変わらない', (tester) async {
      await pumpReader(tester);
      final frame = tester.getRect(find.byType(NovelContentBody));

      // 操作バーを出す。位置バーに、今のページと総ページ数が出る
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      final pages = find.textContaining(RegExp(r'^1 / \d+$'));
      final label = tester.widget<Text>(pages).data;

      // 端末のバーが出てきて、余白が届く
      await deviceInsets(tester, barsShown);
      expect(tester.getRect(find.byType(NovelContentBody)), frame);
      expect(tester.widget<Text>(pages).data, label);

      // 操作バーを隠す。端末のバーも隠れて、余白が 0 に戻る
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      await deviceInsets(tester, FakeViewPadding.zero);
      expect(tester.getRect(find.byType(NovelContentBody)), frame);

      // もう一度出しても、ページの数は同じ
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(pages).data, label);
      await drain(tester);
    });
  });
}
