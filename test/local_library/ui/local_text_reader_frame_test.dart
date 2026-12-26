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

  group('端末のバー', () {
    testWidgets('設定の読み込みがあとから終わっても、隠したまま', (tester) async {
      // 開いた時点では設定がまだ読み込み中で、あとから届く
      await pumpReader(tester);

      expect(barRequests, ['隠す']);
      await drain(tester);
    });

    testWidgets('ページを送っても、操作バーを出しても、隠したまま', (tester) async {
      await pumpReader(tester);

      await tester.tapAt(const Offset(20, 300));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);

      expect(barRequests, ['隠す']);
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
    // Web 小説の読書画面（novel_page_frame_test.dart）と同じ配置
    testWidgets('本文も位置バーも、端末の余白を同じように避ける', (tester) async {
      await pumpReader(
        tester,
        insets: const FakeViewPadding(left: 30, top: 40, right: 20, bottom: 24),
      );

      // 下の帯は、端末の下のバーの高さ（24）。その上に位置バー（48）
      expect(
        tester.getRect(find.byType(NovelContentBody)),
        const Rect.fromLTRB(30, 40, 380, 728),
      );
      expect(
        tester.getRect(find.byType(ReaderPositionBar)),
        const Rect.fromLTRB(30, 728, 380, 776),
      );
      await drain(tester);
    });

    testWidgets('端末のバーが隠れて下の余白が 0 と届いても、位置バーと本文の下の端は動かない', (
      tester,
    ) async {
      // 開いた時点では、端末の下のバー（48）が出ている
      await pumpReader(tester, insets: const FakeViewPadding(bottom: 48));
      final bar = tester.getRect(find.byType(ReaderPositionBar));
      expect(bar.bottom, 800 - 48);

      // バーが隠れると、余白は 0 と届く
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewPadding = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      expect(tester.getRect(find.byType(ReaderPositionBar)), bar);
      expect(tester.getRect(find.byType(NovelContentBody)).bottom, bar.top);
      await drain(tester);
    });

    testWidgets('操作バーを出しても、本文の枠とページの数は変わらない', (tester) async {
      await pumpReader(
        tester,
        insets: const FakeViewPadding(top: 40, bottom: 24),
      );
      final frame = tester.getRect(find.byType(NovelContentBody));
      final pages = find.textContaining(RegExp(r'^1 / \d+$'));
      final label = tester.widget<Text>(pages).data;

      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);

      expect(tester.getRect(find.byType(NovelContentBody)), frame);
      expect(tester.widget<Text>(pages).data, label);
      await drain(tester);
    });
  });
}
