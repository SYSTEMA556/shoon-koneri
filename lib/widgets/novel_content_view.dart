import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/body_geometry.dart';
import 'package:novelty/reader/body_range.dart';
import 'package:novelty/reader/horizontal_body.dart';
import 'package:novelty/reader/reader_text_locator.dart';
import 'package:novelty/widgets/kenten_text_widget.dart';
import 'package:novelty/widgets/ruby_text_widget.dart';

/// 小説のコンテンツを表示するウィジェット。
class NovelContentView extends HookWidget {
  /// コンストラクタ。
  const NovelContentView({
    required this.elements,
    this.isRubyEnabled = true,
    this.highlight,
    this.locator,
    super.key,
  });

  /// 小説のコンテンツ要素のリスト。
  final List<NovelContentElement> elements;

  /// ルビの表示設定。
  final bool isRubyEnabled;

  /// 背景色を付ける範囲と、その色（読み上げ中の文など。無ければ null）
  final BodyHighlight? highlight;

  /// 画面の上の場所から本文位置を求める窓口（渡せば、求め方を登録する）。
  final ReaderTextLocator? locator;

  @override
  Widget build(BuildContext context) {
    // 色を付けた範囲の先頭に置く目印（自動スクロールの基準）
    final anchorKey = useMemoized(GlobalKey.new);
    // 文字を並べた部品（たたいた場所の文字を調べるのに使う）
    final textKey = useMemoized(GlobalKey.new);

    // 範囲が画面外に出たら、画面の上寄りに来るようスクロールする
    final highlightStart = highlight?.range.start;
    useEffect(() {
      if (highlightStart == null) return null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _revealAnchor(anchorKey);
      });
      return null;
    }, [highlightStart]);

    final defaultStyle = DefaultTextStyle.of(context).style;

    // ルビの高さを考慮して、行の高さを少し多めに確保する
    // ルビ無効時は StrutStyle を使わず、lineHeight をそのまま反映
    // スタイル計算をメモ化してパフォーマンスを向上
    final strutStyle = useMemoized(
      () => isRubyEnabled
          ? StrutStyle(
              fontSize: defaultStyle.fontSize,
              height: 1.8, // 行間の倍率
              forceStrutHeight: true,
            )
          : null,
      [defaultStyle.fontSize, isRubyEnabled],
    );

    // 本文を、並べるものの列に直す（計算は horizontal_body.dart）。
    // 本文・ルビの設定・色を付ける範囲が変わったときだけ、やり直す
    final range = highlight?.range;
    final pieces = useMemoized(
      () => layoutHorizontalBody(
        elements,
        isRubyEnabled: isRubyEnabled,
        highlight: range,
      ),
      [elements, isRubyEnabled, range],
    );
    // 並べるもの1つを、部品1つに直す
    final highlightColor = highlight?.color;
    final spans = useMemoized(
      () => _spansOf(
        pieces,
        defaultStyle,
        highlightColor: highlightColor,
        anchorKey: anchorKey,
      ),
      [pieces, defaultStyle, highlightColor],
    );

    // たたいた場所の文字の本文位置の求め方を、窓口に登録する
    final offsets = useMemoized(() => SpanOffsets.of(pieces), [pieces]);
    useEffect(
      () => locator?.attach(
        (globalPosition) => _bodyOffsetAt(textKey, offsets, globalPosition),
      ),
      [locator, textKey, offsets],
    );

    return RichText(
      key: textKey,
      strutStyle: strutStyle,
      text: TextSpan(
        style: defaultStyle,
        children: spans,
      ),
    );
  }

  /// 画面全体での場所 [globalPosition] にある文字の、本文位置。
  ///
  /// 行の左右の外は、その行の端の文字として扱う。本文の上下の外と、
  /// 空の行は null。
  static int? _bodyOffsetAt(
    GlobalKey textKey,
    SpanOffsets offsets,
    Offset globalPosition,
  ) {
    final paragraph = textKey.currentContext?.findRenderObject();
    if (paragraph is! RenderParagraph ||
        !paragraph.attached ||
        !paragraph.hasSize) {
      return null;
    }
    final local = paragraph.globalToLocal(globalPosition);
    if (local.dy < 0 || local.dy >= paragraph.size.height) return null;
    // 返ってくるのは文字と文字の間の位置。どの文字かは、対応の側が決める
    return offsets.bodyOffsetAtCaret(paragraph.getPositionForOffset(local));
  }

  /// 目印が画面外なら、画面の上から2割の位置に来るようスクロールする。
  static void _revealAnchor(GlobalKey anchorKey) {
    final anchorContext = anchorKey.currentContext;
    if (anchorContext == null) return;
    final box = anchorContext.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    final scrollable = Scrollable.maybeOf(anchorContext);
    if (scrollable == null) return;
    final position = scrollable.position;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;

    // 行き先は body_geometry.dart が決める（見えていれば、動かさない）
    final target = anchorRevealTarget(
      // 目印を画面の上端に置くときのスクロール位置
      top: viewport.getOffsetToReveal(box, 0).offset,
      pixels: position.pixels,
      viewport: position.viewportDimension,
      min: position.minScrollExtent,
      max: position.maxScrollExtent,
    );
    if (target == null) return;
    unawaited(
      position.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      ),
    );
  }

  /// 小説のコンテンツ要素から`InlineSpan`のリストを生成するヘルパーメソッド。
  ///
  /// [highlight] を指定すると、その範囲に背景色を付け、範囲の先頭に
  /// [anchorKey] の目印を置く。並べ方そのものは `layoutHorizontalBody` が決め、
  /// ここでは並べるもの1つを部品1つに直すだけ。
  static List<InlineSpan> buildSpans(
    List<NovelContentElement> elements,
    TextStyle style, {
    bool isRubyEnabled = true,
    BodyHighlight? highlight,
    Key? anchorKey,
  }) => _spansOf(
    layoutHorizontalBody(
      elements,
      isRubyEnabled: isRubyEnabled,
      highlight: highlight?.range,
      anchored: anchorKey != null,
    ),
    style,
    highlightColor: highlight?.color,
    anchorKey: anchorKey,
  );

  // 並べるものの列を、同じ数の部品の列に直す（1対1。順も長さも変えない）
  static List<InlineSpan> _spansOf(
    List<BodyPiece> pieces,
    TextStyle style, {
    required Color? highlightColor,
    required Key? anchorKey,
  }) {
    final highlightStyle = style.copyWith(backgroundColor: highlightColor);
    Widget colored(Widget child, {required bool highlighted}) =>
        highlighted && highlightColor != null
        ? DecoratedBox(
            decoration: BoxDecoration(color: highlightColor),
            child: child,
          )
        : child;

    return [
      for (final piece in pieces)
        switch (piece) {
          BodyText(:final text, :final highlighted) => TextSpan(
            text: text,
            style: highlighted ? highlightStyle : style,
          ),
          // ルビ有効時: WidgetSpanを使用してルビを表示
          BodyRuby(:final base, :final ruby, :final highlighted) => WidgetSpan(
            child: colored(
              RubySpan(base: base, ruby: ruby, style: style),
              highlighted: highlighted,
            ),
          ),
          // 横書きでは各文字の上に点を表示する
          BodyKenten(:final base, :final mark, :final highlighted) =>
            WidgetSpan(
              child: colored(
                KentenSpan(base: base, mark: mark, style: style),
                highlighted: highlighted,
              ),
            ),
          BodyLineBreak() => const TextSpan(text: '\n'),
          // 色を付けた範囲の先頭に置く目印（自動スクロールの基準）
          BodyAnchor() => WidgetSpan(child: SizedBox.shrink(key: anchorKey)),
        },
    ];
  }
}
