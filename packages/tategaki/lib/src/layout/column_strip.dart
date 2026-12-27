import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'package:tategaki/src/layout/column.dart';
import 'package:tategaki/src/layout/tategaki_layout.dart';

/// 横に並んだ列の帯の中の、場所の計算（部品を知らない）
///
/// スクロールの表示（`TategakiText`）は、列を読み始めの側から順に横へ並べる。
/// 「何番目の列がどこから始まるか」「この場所にあるのはどの列か」「どこへ
/// 動かすか」を、ここで決める。
///
/// 列の幅は [Iterable] で受け、要るところまでしか読まない（列を必要なぶん
/// だけ計算している表示でも、先の列まで計算させないため）。
abstract final class ColumnStrip {
  /// 画面1枚ぶん動くときの、画面の幅に対する割合（少し重ねる）
  static const double pageStepRatio = 0.9;

  /// 列を見える所へ動かすとき、読み始めの端から空ける幅（画面の幅に対する
  /// 割合）。読み進める方向に余裕を持たせるため
  static const double revealLeadRatio = 0.1;

  /// [index] 番目の列の始まり（読み始めの端からの距離）
  ///
  /// [widths] は、読み始めの側から順に並べた列の幅。
  static double startOf(int index, Iterable<double> widths) {
    var start = 0.0;
    for (final width in widths.take(index)) {
      start += width + TategakiLayout.columnSpacing;
    }
    return start;
  }

  /// 読み始めの端から [distance] の所にある列の番号
  ///
  /// [widths] は、読み始めの側から順に並べた列の幅。
  /// 読み始めの端より手前と、最後の列より先は null。
  static int? indexAt(double distance, Iterable<double> widths) {
    if (distance < 0) return null;
    var end = 0.0;
    var index = 0;
    for (final width in widths) {
      end += width + TategakiLayout.columnSpacing;
      if (distance < end) return index;
      index++;
    }
    return null;
  }

  /// 表示の左の端から [dx] の所の、読み始めの端からの距離
  ///
  /// 縦書きは右から並べる（[direction] が左向き）ので、幅 [extent] の表示の
  /// 右の端から測る。左から並べる向きにも合わせる。
  static double distanceFromReadingStart({
    required double dx,
    required double extent,
    required AxisDirection direction,
  }) => direction == AxisDirection.left ? extent - dx : dx;

  /// [pixels] まで読み進めたとき、画面の読み始めの側にある要素の位置
  ///
  /// [pixels] より先まで続く列のうち、中身のある最初の列の、最初の要素。
  /// 中身の無い列（空行）は飛ばす。先に中身のある列が無ければ null。
  static int? firstVisibleElement(
    double pixels,
    Iterable<TategakiColumn> columns,
  ) {
    var end = 0.0;
    for (final column in columns) {
      end += column.width + TategakiLayout.columnSpacing;
      final first = column.firstElementIndex;
      if (end > pixels && first != null) return first;
    }
    return null;
  }

  /// 列（始まり [start]・幅 [width]）を、見える所へ動かす行き先
  ///
  /// 列がまるごと見えていれば（[pixels] から、画面の幅 [viewport] の中）、
  /// 動かさない（null）。はみ出していれば、読み始めの端から
  /// [revealLeadRatio] だけ空けた所に列が来る位置。
  ///
  /// [jump] なら（シークバーでの移動など）、見えていても、列を読み始めの
  /// 端に置く位置を返す。
  ///
  /// 終わりの端には収めていない。動かす時点の動ける範囲で収めること
  /// （列を足した直後は、動ける範囲がまだ広がっていないため）。
  static double? revealTarget({
    required double start,
    required double width,
    required double pixels,
    required double viewport,
    bool jump = false,
  }) {
    if (jump) return start;
    if (start >= pixels && start + width <= pixels + viewport) return null;
    return math.max(0, start - viewport * revealLeadRatio);
  }

  /// 画面1枚ぶん（の [pageStepRatio]）動くときの行き先
  ///
  /// [direction] は、読み進める向きが 1、戻る向きが -1。動ける範囲
  /// （[min]〜[max]）を越えない。すでに端にいて動けなければ null。
  static double? pageTarget({
    required double pixels,
    required double viewport,
    required double min,
    required double max,
    required int direction,
  }) {
    final target = (pixels + viewport * pageStepRatio * direction).clamp(
      min,
      max,
    );
    return (target - pixels).abs() < 1 ? null : target;
  }
}
