import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/reader_text_locator.dart';
import 'package:novelty/widgets/kenten_text_widget.dart';
import 'package:novelty/widgets/ruby_text_widget.dart';

/// 小説のコンテンツを表示するウィジェット。
class NovelContentView extends HookWidget {
  /// コンストラクタ。
  const NovelContentView({
    required this.elements,
    this.isRubyEnabled = true,
    this.highlightStart,
    this.highlightEnd,
    this.highlightColor,
    this.locator,
    super.key,
  });

  /// 小説のコンテンツ要素のリスト。
  final List<NovelContentElement> elements;

  /// ルビの表示設定。
  final bool isRubyEnabled;

  /// 背景色を付ける範囲の開始（本文位置。読み上げ中の文など）
  final int? highlightStart;

  /// 背景色を付ける範囲の終了（本文位置、含まない）
  final int? highlightEnd;

  /// 背景色。
  final Color? highlightColor;

  /// 画面の上の場所から本文位置を求める窓口（渡せば、求め方を登録する）。
  final ReaderTextLocator? locator;

  @override
  Widget build(BuildContext context) {
    // 色を付けた範囲の先頭に置く目印（自動スクロールの基準）
    final anchorKey = useMemoized(GlobalKey.new);
    // 文字を並べた部品（たたいた場所の文字を調べるのに使う）
    final textKey = useMemoized(GlobalKey.new);

    // 範囲が画面外に出たら、画面の上寄りに来るようスクロールする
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

    // span生成処理をメモ化してelementsが変更された時のみ再計算
    final layout = useMemoized(
      () => layoutSpans(
        elements,
        defaultStyle,
        isRubyEnabled: isRubyEnabled,
        highlightStart: highlightStart,
        highlightEnd: highlightEnd,
        highlightColor: highlightColor,
        anchorKey: anchorKey,
      ),
      [
        elements,
        defaultStyle,
        isRubyEnabled,
        highlightStart,
        highlightEnd,
        highlightColor,
      ],
    );

    // たたいた場所の文字の本文位置の求め方を、窓口に登録する
    final offsets = layout.offsets;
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
        children: layout.spans,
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
    if (offsets.length == 0) return null;
    // 返ってくるのは文字と文字の間の位置。文字の右半分をたたくと、
    // 「次の位置・手前寄り」が返るので、手前の文字に直す
    final caret = paragraph.getPositionForOffset(local);
    final index = caret.affinity == TextAffinity.upstream
        ? caret.offset - 1
        : caret.offset;
    return offsets.bodyOffsetAt(index.clamp(0, offsets.length - 1));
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

    // 目印を画面の上端に置くときのスクロール位置
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final visibleStart = position.pixels;
    final visibleEnd = visibleStart + position.viewportDimension * 0.85;
    if (top >= visibleStart && top <= visibleEnd) return;

    final target = (top - position.viewportDimension * 0.2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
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
  /// [highlightStart]〜[highlightEnd]（本文位置）を指定すると、その範囲に
  /// [highlightColor] の背景色を付け、範囲の先頭に [anchorKey] の目印を置く。
  static List<InlineSpan> buildSpans(
    List<NovelContentElement> elements,
    TextStyle style, {
    bool isRubyEnabled = true,
    int? highlightStart,
    int? highlightEnd,
    Color? highlightColor,
    Key? anchorKey,
  }) => layoutSpans(
    elements,
    style,
    isRubyEnabled: isRubyEnabled,
    highlightStart: highlightStart,
    highlightEnd: highlightEnd,
    highlightColor: highlightColor,
    anchorKey: anchorKey,
  ).spans;

  /// [buildSpans] の並びと、その並びでの位置を本文位置に直す対応を、
  /// 1回の走査で作る（別々に作ると、ずれる元になる）。
  static ({List<InlineSpan> spans, SpanOffsets offsets}) layoutSpans(
    List<NovelContentElement> elements,
    TextStyle style, {
    bool isRubyEnabled = true,
    int? highlightStart,
    int? highlightEnd,
    Color? highlightColor,
    Key? anchorKey,
  }) {
    final hasHighlight =
        highlightStart != null &&
        highlightEnd != null &&
        highlightColor != null;
    // hasHighlight が false のときは使われない
    final hlStart = highlightStart ?? 0;
    final hlEnd = highlightEnd ?? 0;
    final highlightStyle = hasHighlight
        ? style.copyWith(backgroundColor: highlightColor)
        : style;

    final spans = <InlineSpan>[];
    final runs = <_SpanRun>[];
    // 本文位置
    var offset = 0;
    // 並べた文字の中での位置（埋め込みは1文字ぶん）
    var shown = 0;

    // 文字をそのまま並べる（[from] は先頭の文字の本文位置）
    void addText(String text, TextStyle textStyle, int from) {
      if (text.isEmpty) return;
      spans.add(TextSpan(text: text, style: textStyle));
      runs.add(_SpanRun(shown, from, _SpanRunKind.text));
      shown += text.length;
    }

    // 部品を1つ埋め込む（[from] は、それが表す文字の先頭の本文位置）
    void addEmbedded(Widget child, int from) {
      spans.add(WidgetSpan(child: child));
      runs.add(_SpanRun(shown, from, _SpanRunKind.embedded));
      shown += 1;
    }

    // 範囲の先頭がこの要素内なら目印を置く
    void addAnchorIfStartsIn(int from, int to) {
      if (!hasHighlight || anchorKey == null) return;
      if (hlStart >= from && hlStart < to) {
        addEmbedded(SizedBox.shrink(key: anchorKey), hlStart);
      }
    }

    bool overlaps(int from, int to) =>
        hasHighlight && from < hlEnd && to > hlStart;

    for (final element in elements) {
      switch (element) {
        case PlainText():
          final text = element.text;
          final end = offset + text.length;
          if (!overlaps(offset, end)) {
            addText(text, style, offset);
          } else {
            // 範囲の前・中・後に分けて、中だけ色を付ける
            final from = (hlStart - offset).clamp(0, text.length);
            final to = (hlEnd - offset).clamp(0, text.length);
            addText(text.substring(0, from), style, offset);
            addAnchorIfStartsIn(offset, end);
            addText(text.substring(from, to), highlightStyle, offset + from);
            addText(text.substring(to), style, offset + to);
          }
          offset = end;
        case RubyText():
          final start = offset;
          final end = offset + element.base.length;
          addAnchorIfStartsIn(start, end);
          final rubyStyle = overlaps(start, end) ? highlightStyle : style;
          offset = end;
          if (isRubyEnabled) {
            // ルビ有効時: WidgetSpanを使用してルビを表示
            addEmbedded(
              _highlightBox(
                highlighted: rubyStyle != style,
                color: highlightColor,
                child: RubySpan(
                  base: element.base,
                  ruby: element.ruby,
                  style: style,
                ),
              ),
              start,
            );
          } else {
            // ルビ無効時: ベーステキストのみ表示
            addText(element.base, rubyStyle, start);
          }
        case Kenten():
          final start = offset;
          final end = offset + element.base.length;
          addAnchorIfStartsIn(start, end);
          final highlighted = overlaps(start, end);
          offset = end;
          // 横書きでは各文字の上に点を表示する
          addEmbedded(
            _highlightBox(
              highlighted: highlighted,
              color: highlightColor,
              child: KentenSpan(
                base: element.base,
                mark: element.mark,
                style: style,
              ),
            ),
            start,
          );
        case NewLine():
          addAnchorIfStartsIn(offset, offset + 1);
          spans.add(const TextSpan(text: '\n'));
          runs.add(_SpanRun(shown, offset, _SpanRunKind.lineBreak));
          shown += 1;
          offset += 1;
      }
    }

    return (spans: spans, offsets: SpanOffsets._(runs, length: shown));
  }

  static Widget _highlightBox({
    required bool highlighted,
    required Color? color,
    required Widget child,
  }) {
    if (!highlighted || color == null) return child;
    return DecoratedBox(
      decoration: BoxDecoration(color: color),
      child: child,
    );
  }
}

// 並べた文字の、ひと続きの種類
enum _SpanRunKind {
  // そのまま並べた文字（1文字が、本文の1文字）
  text,

  // 埋め込んだ部品（ルビ・傍点・目印。1文字ぶんの場所で、本文の何文字かを表す）
  embedded,

  // 改行
  lineBreak,
}

// 並べた文字の、ひと続き（[shown] から、次のひと続きの手前まで）
@immutable
class _SpanRun {
  const _SpanRun(this.shown, this.body, this.kind);

  // 並べた文字の中での、先頭の位置
  final int shown;

  // 先頭の文字の本文位置
  final int body;

  final _SpanRunKind kind;

  // 並べた文字の中での位置 [index] の、本文位置
  int bodyOffsetAt(int index) =>
      kind == _SpanRunKind.text ? body + (index - shown) : body;
}

/// 横書きで並べた文字の中での位置と、本文位置の対応。
///
/// 画面に並べる文字は、本文と数え方が違う。ルビ・傍点は1つの埋め込み
/// （1文字ぶん）で親文字の何文字かを表し、読み上げ中は色を付ける範囲の先頭に
/// 目印の埋め込みが1つ入る。たたいた場所の文字を本文位置に直すのに使う。
@immutable
class SpanOffsets {
  const SpanOffsets._(this._runs, {required this.length});

  // ひと続きごとの対応（並べた順）
  final List<_SpanRun> _runs;

  /// 並べた文字の総数（埋め込みは1文字と数える）。
  final int length;

  /// 並べた文字の中での位置 [index] にある文字の、本文位置。
  ///
  /// 改行の位置（行の終わりより先をたたいたとき）は、その行の最後の文字。
  /// 空の行と、範囲の外は null。
  int? bodyOffsetAt(int index) {
    final run = _runAt(index);
    if (run == null) return null;
    if (run.kind != _SpanRunKind.lineBreak) return run.bodyOffsetAt(index);
    final before = _runAt(index - 1);
    if (before == null || before.kind == _SpanRunKind.lineBreak) return null;
    return before.bodyOffsetAt(index - 1);
  }

  // 位置 [index] を含むひと続き（範囲の外なら null）
  _SpanRun? _runAt(int index) {
    if (index < 0 || index >= length) return null;
    // 先頭の位置が index 以下の、最後のひと続きを二分探索で探す
    var low = 0;
    var high = _runs.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_runs[mid].shown <= index) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return _runs[low];
  }
}
