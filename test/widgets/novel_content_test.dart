import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/reader_frame.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content.dart';
import 'package:novelty/widgets/novel_content_view.dart';
import 'package:tategaki/tategaki.dart';

/// テスト用のデフォルトAppSettingsインスタンス。
AppSettings get defaultTestSettings => const AppSettings(
  isVertical: false,
  fontSize: 16,
  themeMode: ThemeMode.system,
  lineHeight: 1.5,
  isIncognito: false,
  isPageFlip: false,
  isRubyEnabled: true,
);

void main() {
  // ダミーの小説コンテンツデータ
  final testContent = <NovelContentElement>[
    NovelContentElement.plainText('これはテストの1行目です。'),
    NovelContentElement.plainText('これはテストの2行目です。'),
  ];

  // 各テストでウィジェットをポンプするためのヘルパー関数
  Future<void> pumpWidget(
    WidgetTester tester, {
    required AsyncValue<List<NovelContentElement>> contentValue,
    required AsyncValue<AppSettings> settingsValue,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelContentBody(
            source: NovelSource.narou,
            workId: 'n1234ab',
            episode: 1,
            content: contentValue,
            settings: settingsValue,
          ),
        ),
      ),
    );
  }

  testWidgets('設定とコンテンツがローディング中の場合、CircularProgressIndicatorが表示されること', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      contentValue: const AsyncLoading(),
      settingsValue: const AsyncLoading(),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('コンテンツがエラーの場合、エラーメッセージが表示されること', (tester) async {
    final exception = Exception('Content Error');
    await pumpWidget(
      tester,
      contentValue: AsyncValue.error(exception, StackTrace.empty),
      settingsValue: AsyncData(defaultTestSettings),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Error: $exception'), findsOneWidget);
  });

  testWidgets('設定がエラーの場合、エラーメッセージが表示されること', (tester) async {
    final exception = Exception('Settings Error');
    await pumpWidget(
      tester,
      contentValue: AsyncData(testContent),
      settingsValue: AsyncValue.error(exception, StackTrace.empty),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Error: $exception'), findsOneWidget);
  });

  testWidgets('データ取得成功時、横書き設定でNovelContentViewが表示されること', (tester) async {
    await pumpWidget(
      tester,
      contentValue: AsyncData(testContent),
      settingsValue: AsyncData(defaultTestSettings.copyWith(isVertical: false)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NovelContentView), findsOneWidget);
    expect(find.byType(TategakiText), findsNothing);

    final richText = tester.widget<RichText>(find.byType(RichText));
    final textSpan = richText.text as TextSpan;
    expect(textSpan.toPlainText(), 'これはテストの1行目です。これはテストの2行目です。');
  });

  testWidgets('データ取得成功時、縦書き設定でTategakiTextが表示されること', (tester) async {
    await pumpWidget(
      tester,
      contentValue: AsyncData(testContent),
      settingsValue: AsyncData(defaultTestSettings.copyWith(isVertical: true)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TategakiText), findsOneWidget);
    expect(find.byType(NovelContentView), findsNothing);
  });

  testWidgets('縦書き設定でTategakiTextがレンダリングされること', (tester) async {
    await pumpWidget(
      tester,
      contentValue: AsyncData(testContent),
      settingsValue: AsyncData(defaultTestSettings.copyWith(isVertical: true)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TategakiText), findsOneWidget);
  });

  testWidgets('ページめくり縦書きでは固定フォントがDefaultTextStyle経由で適用されること', (tester) async {
    await pumpWidget(
      tester,
      contentValue: AsyncData(testContent),
      settingsValue: AsyncData(
        defaultTestSettings.copyWith(
          isVertical: true,
          isPageFlip: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(TategakiTextPaged), findsOneWidget);

    // TategakiTextPaged は DefaultTextStyle を経由してフォントを継承する
    final defaultTextStyle = tester.widget<DefaultTextStyle>(
      find
          .ancestor(
            of: find.byType(TategakiTextPaged),
            matching: find.byType(DefaultTextStyle),
          )
          .first,
    );
    expect(defaultTextStyle.style.fontFamily, 'GenEiKoburiMincho');
    expect(defaultTextStyle.style.fontFamilyFallback, isNull);
  });

  testWidgets('横書き設定でNovelContentViewがレンダリングされること', (tester) async {
    await pumpWidget(
      tester,
      contentValue: AsyncData(testContent),
      settingsValue: AsyncData(defaultTestSettings.copyWith(isVertical: false)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NovelContentView), findsOneWidget);
  });

  testWidgets('ウィジェット破棄時にUIモードがリセットされること', (tester) async {
    await pumpWidget(
      tester,
      contentValue: AsyncData(testContent),
      settingsValue: AsyncData(defaultTestSettings.copyWith(isVertical: true)),
    );
    await tester.pumpAndSettle();

    // ウィジェットを破棄
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 破棄後もエラーが発生しないことを確認
    expect(tester.takeException(), isNull);
  });

  group('話の先頭の余白（操作バーが重なる高さぶん）', () {
    // 読書画面の枠の中に置いたときの本文
    Future<void> pumpIn(
      WidgetTester tester, {
      required bool isVertical,
      required double overlap,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderOverlap(
              top: overlap,
              child: NovelContentBody(
                source: NovelSource.narou,
                workId: 'n1234ab',
                episode: 1,
                content: AsyncData(testContent),
                settings: AsyncData(
                  defaultTestSettings.copyWith(isVertical: isVertical),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('横書きでは、本文の先頭に、操作バーが重なる高さぶんの余白を入れる', (tester) async {
      await pumpIn(tester, isVertical: false, overlap: 0);
      final plain = tester.getRect(find.byType(NovelContentView)).top;

      await pumpIn(tester, isVertical: false, overlap: 80);

      expect(tester.getRect(find.byType(NovelContentView)).top, plain + 80);
    });

    testWidgets('先頭の余白は、読み進めると流れていく（画面には残らない）', (tester) async {
      await pumpIn(tester, isVertical: false, overlap: 80);

      final view = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      // 余白は、スクロールする中身の側にある（外側の枠は縮めない）
      expect(view.padding?.resolve(TextDirection.ltr).top, 16 + 80);
      expect(
        tester.getRect(find.byType(SingleChildScrollView)).top,
        tester.getRect(find.byType(NovelContentBody)).top,
      );
    });

    testWidgets('縦書きでは、余白を足さない（操作バーは全部の行の頭に重なるため）', (tester) async {
      await pumpIn(tester, isVertical: true, overlap: 0);
      final plain = tester.getRect(find.byType(TategakiText));

      await pumpIn(tester, isVertical: true, overlap: 80);

      expect(tester.getRect(find.byType(TategakiText)), plain);
    });
  });

  group('端末のバーの表示', () {
    final uiModeCalls = <MethodCall>[];

    setUp(() {
      uiModeCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            SystemChannels.platform,
            (methodCall) async {
              if (methodCall.method == 'SystemChrome.setEnabledSystemUIMode') {
                uiModeCalls.add(methodCall);
              }
              return null;
            },
          );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    // 前後の話のぶんも同時に作られるので、本文の部品が1つずつ切り替えると、
    // 隣の話が外れただけで、読んでいる最中にバーが出てしまう。
    // 切り替えは読書画面の側（useReaderSystemBars）が持つ
    testWidgets('本文の部品は、作られても外れても、端末のバーの表示に触らない', (tester) async {
      for (final isVertical in [true, false]) {
        await pumpWidget(
          tester,
          contentValue: AsyncData(testContent),
          settingsValue: AsyncData(
            defaultTestSettings.copyWith(isVertical: isVertical),
          ),
        );
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox())),
      );
      await tester.pumpAndSettle();

      expect(uiModeCalls, isEmpty);
    });
  });
}
