import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 端末の下のバーが取っている高さ。
///
/// 戻る・ホームのボタンの帯（[viewPaddingBottom]）と、端末がジェスチャーを
/// 受け取る領域（[gestureInsetBottom]）の大きいほう。
double systemBottomBarHeight({
  required double viewPaddingBottom,
  required double gestureInsetBottom,
}) => math.max(viewPaddingBottom, gestureInsetBottom);

/// 縦書きモード時のホームジェスチャー誤爆を防ぐための透明シールド
///
/// 画面下部のシステムジェスチャー領域に配置し、垂直スワイプを
/// 消費することでホームジェスチャーとの競合を回避します。
class GestureShield extends StatelessWidget {
  /// コンストラクタ
  const GestureShield({super.key});

  /// シールドの追加高さ（システムジェスチャー領域に加える余裕）
  static const double _kExtraHeight = 40;

  @override
  Widget build(BuildContext context) {
    final systemGestureInsets = MediaQuery.of(context).systemGestureInsets;
    final shieldHeight = systemGestureInsets.bottom + _kExtraHeight;

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      height: shieldHeight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) {},
        onVerticalDragUpdate: (_) {},
        onVerticalDragEnd: (_) {},
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// 読書画面の下の「触っても何も起きない帯」（フォークで追加）。
///
/// Android の戻る・ホームのボタンやジェスチャーを使うときに、指が
/// ページ送りやシークバーに触れないよう、タップとスワイプをすべて吸い込む。
/// [Stack] の中に置く。
class ReaderBottomGuard extends StatelessWidget {
  /// コンストラクタ。
  const ReaderBottomGuard({required this.height, super.key});

  /// 帯の高さ（[heightOf] で求める）。
  final double height;

  /// 画面の下に空けておく帯の高さ。
  ///
  /// 次の3つのうち、いちばん大きいもの。
  /// - 画面の高さの [percent]%（利用者が広げたぶん）
  /// - 今、端末の下のバー（ボタン・ジェスチャーの領域）が取っている高さ
  /// - 隠れている下のバーのために空けておく高さ（[hiddenBarHeight]）
  ///
  /// 読書中は端末のバーを隠していて、端末からは「取っている高さは無い」と
  /// 届く。それでもバーは下の端からのスワイプでまた出てくるので、隠す前の
  /// 高さ（reader_system_bars.dart が覚えている）を空けておく。
  static double heightOf(
    BuildContext context,
    int percent, {
    double hiddenBarHeight = 0,
  }) {
    final media = MediaQuery.of(context);
    final chosen = media.size.height * percent.clamp(0, 25) / 100;
    final visibleBar = systemBottomBarHeight(
      viewPaddingBottom: media.viewPadding.bottom,
      gestureInsetBottom: media.systemGestureInsets.bottom,
    );
    return [chosen, visibleBar, hiddenBarHeight].reduce(math.max);
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      height: height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        onVerticalDragStart: (_) {},
        onVerticalDragUpdate: (_) {},
        onVerticalDragEnd: (_) {},
        onHorizontalDragStart: (_) {},
        onHorizontalDragUpdate: (_) {},
        onHorizontalDragEnd: (_) {},
        child: const SizedBox.expand(),
      ),
    );
  }
}
