/// 本文のまわりの長さの計算（余白・スクロールの行き先と割合）。
///
/// 本文を描く部品（`NovelContentBody`・`NovelContentView`）が、画面や
/// スクロールから読んだ値をここへ渡して、決まった長さを受け取る。
library;

import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:novelty/reader/line_length.dart';

/// 本文と画面の端のあいだに、最低でも空ける幅。
const double bodyMargin = 16;

/// 色を付けた文が「見えている」とみなす帯（画面の上からの割合）。
///
/// 下の端ぎりぎりでは読みにくいので、少し手前までを帯にする。
const double anchorVisibleRatio = 0.85;

/// 色を付けた文を動かして置く所（画面の上からの割合）。
const double anchorRevealRatio = 0.2;

/// 色を付けた文（[top] は、その頭を画面の上の端に置くときのスクロール位置）が
/// 見える所に来るよう動かす行き先。
///
/// 見えている帯（[pixels] から、画面の高さ [viewport] の
/// [anchorVisibleRatio] まで）の中にあれば、動かさない（null）。外なら、画面の
/// 上から [anchorRevealRatio] の所に来る位置を、動ける範囲（[min]〜[max]）に
/// 収めて返す。
double? anchorRevealTarget({
  required double top,
  required double pixels,
  required double viewport,
  required double min,
  required double max,
}) {
  final visibleEnd = pixels + viewport * anchorVisibleRatio;
  if (top >= pixels && top <= visibleEnd) return null;
  return (top - viewport * anchorRevealRatio).clamp(min, max);
}

/// 縦書きの本文のまわりの余白。
///
/// 左右は、端末の戻る操作の領域（[gestureInsets]）を避ける。狭ければ
/// [bodyMargin]。上下は [bodyMargin]。
EdgeInsets verticalBodyPadding(EdgeInsets gestureInsets) => EdgeInsets.only(
  left: math.max(bodyMargin, gestureInsets.left),
  right: math.max(bodyMargin, gestureInsets.right),
  top: bodyMargin,
  bottom: bodyMargin,
);

/// 横書きの本文のまわりの余白。
///
/// 下は、端末のホーム操作の領域（[gestureInsets]）を避ける。狭ければ
/// [bodyMargin]。左右は [bodyMargin]。上の余白は、スクロールする中身の先頭に
/// 入れるので、ここでは取らない。
EdgeInsets horizontalBodyPadding(EdgeInsets gestureInsets) => EdgeInsets.only(
  left: bodyMargin,
  right: bodyMargin,
  bottom: math.max(bodyMargin, gestureInsets.bottom),
);

/// 縦書きページ送りの余白。
///
/// ページは画面いっぱいに取ったまま（めくる操作を受け付けるため）、列の高さを
/// 上限 [lineLimit] までに抑える。高さ [viewHeight] の画面で、[padding] を
/// 引いた高さが上限を超えるぶんを、下の余白に回す。
EdgeInsets pagedBodyPadding(
  EdgeInsets padding, {
  required double viewHeight,
  required double? lineLimit,
}) {
  final available = viewHeight - padding.vertical;
  final extra = available - clampLineExtent(available, lineLimit);
  return padding.copyWith(bottom: padding.bottom + extra);
}

/// スクロール位置 [pixels] の、動ける範囲（0〜[max]）の中での割合（0〜1）。
///
/// 動ける範囲が無ければ null。
double? scrollFraction({required double pixels, required double max}) =>
    max <= 0 ? null : (pixels / max).clamp(0.0, 1.0);
