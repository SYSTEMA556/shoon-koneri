import 'package:flutter/material.dart';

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

/// 読書画面の下の端の「触っても何も起きない領域」（フォークで追加）。
///
/// Android の戻る・ホームのボタンやジェスチャーを使うときに、指が
/// ページ送りやシークバーに触れないよう、タップとスワイプをすべて吸い込む。
/// 見た目は無く、場所も取らない。[Stack] の中で、本文の上に重ねて置く。
class ReaderBottomGuard extends StatelessWidget {
  /// コンストラクタ。
  const ReaderBottomGuard({required this.height, super.key});

  /// 領域の高さ（reader_insets.dart の bottomGuardHeight で求める）。
  final double height;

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
