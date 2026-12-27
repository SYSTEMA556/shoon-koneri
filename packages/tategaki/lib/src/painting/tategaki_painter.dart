import 'package:flutter/rendering.dart';

import 'package:tategaki/src/highlight.dart';
import 'package:tategaki/src/layout/column.dart';
import 'package:tategaki/src/layout/tategaki_layout.dart';

/// 縦書きテキストを描画するCustomPainter
class TategakiPainter extends CustomPainter {
  /// コンストラクタ
  const TategakiPainter({
    required this.metrics,
    this.highlight,
  });

  /// レイアウトメトリクス
  final TategakiMetrics metrics;

  /// 背景色を付ける範囲（なければ null）
  final TategakiHighlight? highlight;

  @override
  void paint(Canvas canvas, Size size) {
    // クリップ領域（可視領域）を取得
    // 親ウィジェット（SingleChildScrollViewなど）がクリップしていない場合は
    // Rect.largestなどが返るため、常に描画される（安全）
    final clipRect = canvas.getLocalClipBounds();

    // 各列の左端。コンテンツ幅がキャンバス幅より小さい場合の中央揃えも含め、
    // 並びの計算は TategakiLayout にある（場所から要素を求める計算と共用）
    final lefts = TategakiLayout.columnLefts(metrics, size.width);

    for (var i = 0; i < metrics.columns.length; i++) {
      final column = metrics.columns[i];
      // 最初の列はスペースなし、2列目以降はスペースあり
      final spacing = i == 0 ? 0.0 : TategakiLayout.columnSpacing;
      final currentColumnX = lefts[i];
      final nextColumnX = currentColumnX + spacing + column.width;

      // 描画最適化: 列が可視領域に含まれているか判定
      // Tategakiは右から左へ並ぶため
      // 列の描画範囲: Left = currentColumnX, Right = nextColumnX
      final columnRect = Rect.fromLTRB(
        currentColumnX,
        0, // 上端
        nextColumnX,
        size.height, // 下端
      );

      // overlapsは境界線上も含むため安全
      if (!clipRect.overlaps(columnRect)) continue;

      highlight?.paintColumn(canvas, column, Offset(currentColumnX, 0));
      for (final placed in column.placedItems) {
        placed.item.paintable.paint(
          canvas,
          Offset(currentColumnX + placed.blockOffset, placed.inlineOffset),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant TategakiPainter oldDelegate) {
    return metrics != oldDelegate.metrics || highlight != oldDelegate.highlight;
  }
}
