import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/line_length.dart';
import 'package:novelty/reader/reader_frame.dart';
import 'package:novelty/reader/reader_navigation.dart';
import 'package:novelty/reader/reader_width.dart';
import 'package:novelty/repositories/novel_repository.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/font_family.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/utils/tategaki_converter.dart';
import 'package:novelty/widgets/novel_content_view.dart';
import 'package:tategaki/tategaki.dart';

/// 小説のコンテンツを表示するウィジェット。
///
/// 1話ぶんの本文を読み込んで [NovelContentBody] に渡す。
class NovelContent extends HookConsumerWidget {
  /// コンストラクタ。
  const NovelContent({
    required this.source,
    required this.workId,
    required this.episode,
    this.revised,
    this.heading,
    this.navigation,
    this.highlightStart,
    this.highlightEnd,
    super.key,
  });

  /// 提供サイト（プロバイダ）。
  final NovelSource source;

  /// サイト共通の作品ID（なろうはNコード）。
  final String workId;

  /// 小説のエピソード番号
  final int episode;

  /// 改稿日時
  final String? revised;

  /// 話の先頭の余白に出す題（[NovelContentBody.heading]）。
  final String? heading;

  /// 全体のどこにいるかの表示・シークバーでの移動（使わなければ null）。
  final ReaderNavigation? navigation;

  /// 背景色を付ける範囲の開始（本文位置。読み上げ中の文など）。
  final int? highlightStart;

  /// 背景色を付ける範囲の終了（本文位置、含まない）。
  final int? highlightEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final contentAsync = ref.watch(
      novelContentProvider(
        source: source,
        workId: workId,
        episode: episode,
        revised: revised,
      ),
    );

    // 端末の余白（セーフエリア）は、ここでは避けない。
    // 読書画面の枠（reader_frame.dart）が1か所で決める
    return NovelContentBody(
      source: source,
      workId: workId,
      episode: episode,
      settings: settings,
      content: contentAsync,
      heading: heading,
      navigation: navigation,
      highlightStart: highlightStart,
      highlightEnd: highlightEnd,
    );
  }
}

/// 設定とコンテンツの状態に応じて表示を切り替えるウィジェット。
///
/// サイトから取得した本文だけでなく、ローカルのテキストファイルの
/// 表示にも再利用する。
class NovelContentBody extends HookWidget {
  /// コンストラクタ
  const NovelContentBody({
    required this.workId,
    required this.episode,
    required this.settings,
    required this.content,
    this.source,
    this.heading,
    this.highlightStart,
    this.highlightEnd,
    this.navigation,
    super.key,
  });

  /// 提供サイト（プロバイダ）。ローカルファイル表示時は null。
  final NovelSource? source;

  /// サイト共通の作品ID（なろうはNコード）。
  ///
  /// スクロール位置を保存するキーにも使用する。
  final String workId;

  /// 小説のエピソード番号
  final int episode;

  /// 設定の状態
  final AsyncValue<AppSettings> settings;

  /// コンテンツの状態
  final AsyncValue<List<NovelContentElement>> content;

  /// 話の先頭の余白に出す題（操作バーに出しているものと同じ。無ければ null）。
  ///
  /// 横書きでは、話の先頭に、操作バーが重なる高さぶんの余白を入れる
  /// （[ReaderOverlap]）。操作バーを出していない間も、話の先頭では題が
  /// 見えるように、その余白に出す。本文の一部なので、読み進めれば本文と
  /// 一緒に流れていく。
  final String? heading;

  /// 背景色を付ける範囲の開始（本文位置。読み上げ中の文など）
  final int? highlightStart;

  /// 背景色を付ける範囲の終了（本文位置、含まない）
  final int? highlightEnd;

  /// 全体のどこにいるかの表示・シークバーでの移動（使わなければ null）
  final ReaderNavigation? navigation;

  @override
  Widget build(BuildContext context) {
    // テーマのbrightnessとテキストカラーの計算をメモ化
    final textColor = useMemoized(() {
      final brightness = Theme.of(context).brightness;
      return brightness == Brightness.dark ? Colors.white : Colors.black;
    }, [Theme.of(context).brightness]);

    // 端末のバー（状態バー・ナビゲーションバー）の表示は、ここでは触らない。
    // 前後の話のぶんも同時に作られるので、読書画面の側が1か所で持つ
    // （reader_system_bars.dart）

    // 縦書き要素への変換をメモ化する。
    // 同一のコンテンツ・ルビ設定なら同じリストインスタンスを返すことで、
    // TategakiText / TategakiTextPaged 側のレイアウトキャッシュが有効になる。
    final contentData = content.value;
    final settingsData = settings.value;
    final conversion = useMemoized(
      () => contentData == null
          ? null
          : TategakiConverter.convertWithOffsets(
              contentData,
              isRubyEnabled: settingsData?.isRubyEnabled ?? true,
            ),
      [contentData, settingsData?.isRubyEnabled],
    );
    final tategakiElements = conversion?.elements;
    // 外から渡されなければ自前で持つ（幅を変えたときの位置合わせに使う）
    final ownNavigation = useMemoized(ReaderNavigation.new);
    useEffect(() => ownNavigation.dispose, [ownNavigation]);
    final nav = navigation ?? ownNavigation
      ..tategakiElementCount = tategakiElements?.length ?? 0;

    // 縦書きで、画面の上の場所から本文位置を求める。縦書きの部品が要素の番号を
    // 答え（tategakiLocator）、それを本文位置に直して、話ごとの窓口に登録する。
    // 横書きは、文字を並べる部品（NovelContentView）が自分で登録する
    final tategakiLocator = useMemoized(TategakiLocator.new);
    final isVertical = settingsData?.isVertical ?? false;
    useEffect(() {
      if (!isVertical || conversion == null) return null;
      return nav.textLocator.attach((globalPosition) {
        final element = tategakiLocator.elementAt(globalPosition);
        return element == null ? null : conversion.bodyOffsetOf(element);
      });
    }, [nav, tategakiLocator, conversion, isVertical]);

    // 横書きの幅を変更すると折り返しが変わる。更新前の進捗を
    // 新しいスクロール範囲に移し、読みかけの位置から大きくずれないようにする。
    final isWindows = Theme.of(context).platform == TargetPlatform.windows;
    final width = settingsData?.readerWidthPercent;
    final previousWidth = useRef<int?>(null);
    useEffect(() {
      final before = previousWidth.value;
      previousWidth.value = width;
      if (!isWindows ||
          before == null ||
          before == width ||
          settingsData?.isVertical != false ||
          !nav.horizontalController.hasClients ||
          !nav.horizontalController.position.hasContentDimensions) {
        return null;
      }
      final position = nav.horizontalController.position;
      if (position.maxScrollExtent <= 0) return null;
      final fraction = (position.pixels / position.maxScrollExtent).clamp(
        0.0,
        1.0,
      );
      var cancelled = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!cancelled && context.mounted) {
          nav.seek(fraction, isVertical: false);
        }
      });
      return () {
        cancelled = true;
      };
    }, [width, isWindows, settingsData?.isVertical, nav]);

    // 読み上げ中の文などに付ける背景色
    final highlightColor = Theme.of(
      context,
    ).colorScheme.primaryContainer.withValues(alpha: 0.6);
    final hlStart = highlightStart;
    final hlEnd = highlightEnd;
    TategakiHighlight? tategakiHighlight;
    if (conversion != null && hlStart != null && hlEnd != null) {
      final range = conversion.elementRange(hlStart, hlEnd);
      tategakiHighlight = TategakiHighlight(
        start: range.start,
        end: range.end,
        color: highlightColor,
      );
    }

    return settings.when(
      data: (settingsData) {
        final body = content.when(
          data: (contentData) {
            // 小説本文は固定のバンドルフォント(源暎こぶり明朝)を使用する
            final textStyle = TextStyle(
              fontSize: settingsData.fontSize,
              color: settingsData.colorTheme.text ?? textColor,
              fontFamily: novelBodyFontFamily,
              height: settingsData.lineHeight,
            );

            // システムジェスチャーエリアを考慮したパディング計算
            // SafeAreaが既にpaddingを適用し、その上にsystemGestureInsetsを追加
            // デスクトップ環境ではsystemGestureInsetsが0なので、最低16pxを確保
            final systemGestureInsets = MediaQuery.of(
              context,
            ).systemGestureInsets;

            // 縦書きモード用（横スクロール）: 左右端のバックジェスチャー領域を確保
            final verticalModePadding = EdgeInsets.only(
              left: math.max(16, systemGestureInsets.left),
              right: math.max(16, systemGestureInsets.right),
              top: 16,
              bottom: 16,
            );

            // 1行の長さの上限（設定で制限している場合のみ）
            final lineLimit = lineExtentLimit(
              maxChars: settingsData.maxLineChars,
              fontSize: settingsData.fontSize,
            );

            // 横書きモード用（縦スクロール）: 下端のホームジェスチャー領域を確保
            // 上の余白は、スクロールする中身の先頭に入れる（下の Column）
            final horizontalModePadding = EdgeInsets.only(
              left: 16,
              right: 16,
              bottom: math.max(16, systemGestureInsets.bottom),
            );

            if (settingsData.isVertical) {
              final elements = tategakiElements!;

              if (settingsData.isPageFlip) {
                return LayoutBuilder(
                  builder: (context, constraints) {
                    // 列の高さを上限までに抑え、余りは下の余白にする
                    // （ページ全体はめくり操作を受け付けたままにするため、
                    // 領域は縮めずに余白で調整する）
                    final available =
                        constraints.maxHeight - verticalModePadding.vertical;
                    final extra =
                        available - clampLineExtent(available, lineLimit);
                    return DefaultTextStyle(
                      style: textStyle,
                      child: TategakiTextPaged(
                        key: PageStorageKey<String>(
                          'novel_paged_${workId}_$episode',
                        ),
                        elements,
                        width: constraints.maxWidth,
                        height: constraints.maxHeight,
                        preservePositionOnResize: isWindows,
                        highlight: tategakiHighlight,
                        locator: tategakiLocator,
                        controller: nav.pageController,
                        onPageCountChanged: (count) =>
                            nav.pageCount.value = count,
                        padding: verticalModePadding.copyWith(
                          bottom: verticalModePadding.bottom + extra,
                        ),
                      ),
                    );
                  },
                );
              }

              // スクロールモード: TategakiText が列単位の遅延レンダリングを行う
              // （ListView.builder による無限リスト）。スクロール位置は
              // PageStorageKey を介して TategakiText 内部の ListView に渡る。
              return Directionality(
                textDirection: TextDirection.rtl,
                child: Padding(
                  padding: verticalModePadding,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return DefaultTextStyle(
                        style: textStyle,
                        child: TategakiText(
                          elements,
                          key: PageStorageKey<String>(
                            'novel_vertical_${workId}_$episode',
                          ),
                          highlight: tategakiHighlight,
                          locator: tategakiLocator,
                          controller: nav.tategakiController,
                          onVisibleElementChanged: nav.onVisibleTategakiElement,
                          // 列の高さを上限までに抑える（上詰め）
                          height: clampLineExtent(
                            constraints.maxHeight,
                            lineLimit,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            }

            // 操作バーが、本文の上の端から重なる高さ
            final overlap = ReaderOverlap.topOf(context);

            return SingleChildScrollView(
              key: PageStorageKey<String>(
                'novel_horizontal_${workId}_$episode',
              ),
              controller: nav.horizontalController,
              padding: horizontalModePadding,
              // 行の幅を上限までに抑え、画面の中央に置く
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: lineLimit ?? double.infinity,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 話の先頭に、操作バーが重なる高さぶんの余白を入れておく
                        // （先頭の数行が、操作バーの下に隠れたままにならない
                        // ように）。読み進めれば、本文と一緒に流れていく
                        if (overlap > 0)
                          _EpisodeHeading(
                            height: overlap,
                            heading: heading,
                            color: textStyle.color,
                          ),
                        const SizedBox(height: 16),
                        RepaintBoundary(
                          child: DefaultTextStyle(
                            style: textStyle,
                            child: NovelContentView(
                              elements: contentData,
                              isRubyEnabled: settingsData.isRubyEnabled,
                              highlightStart: highlightStart,
                              highlightEnd: highlightEnd,
                              highlightColor: highlightColor,
                              locator: nav.textLocator,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) => Center(child: Text('Error: $err')),
        );
        return _decorate(
          settingsData,
          ReaderWidthFrame(
            percent: settingsData.readerWidthPercent,
            child: body,
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => Center(child: Text('Error: $err')),
    );
  }

  /// 色調の背景を付ける。
  ///
  /// 本文の上の指の操作（タップ・長押し・ページ送り）は、読書画面の側に置く
  /// `ReaderTouchSurface` が受ける。
  Widget _decorate(AppSettings settings, Widget body) {
    final background = settings.colorTheme.background;
    return background == null
        ? body
        : ColoredBox(color: background, child: body);
  }
}

/// 話の先頭の余白と、そこに出す題（横書きのとき）。
///
/// 余白の高さは、操作バーが本文に重なる高さ。操作バーを出していない間も、
/// 話の先頭では題が見える。操作バーを出すと、ちょうどその下に隠れる
/// （操作バーにも同じ題が出る）。
class _EpisodeHeading extends StatelessWidget {
  const _EpisodeHeading({
    required this.height,
    required this.heading,
    required this.color,
  });

  final double height;
  final String? heading;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final heading = this.heading;
    return SizedBox(
      height: height,
      child: heading == null || heading.isEmpty
          ? null
          : Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                // 操作バーの題と、同じくらいの高さに置く
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ),
    );
  }
}
