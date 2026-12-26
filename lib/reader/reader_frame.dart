/// 読書画面の枠（フォークで追加）。
///
/// 本文・位置バー・下の帯・読み上げの操作・操作バーを、どこに置くか。
/// 端末の余白（欠き込み、状態バー、ナビゲーションバー）をどう避けるかは
/// ここで決める。Web 小説の読書画面と手持ちの本の読書画面が同じ枠を使うので、
/// 2つの画面で配置が食い違わない。
library;

import 'package:flutter/material.dart';
import 'package:novelty/widgets/gesture_shield.dart';

/// 読書画面の枠。
///
/// 上から、本文（[content]）、位置バー（[positionBar]）、触っても何も
/// 起きない下の帯の順に並べる。読み上げの操作（[readAloudBar]）は本文の
/// 下の端に、操作バー（[controls]）は本文の上の端に重ねる。
///
/// 操作バーを重ねて出すのは、出し入れで本文の枠を変えないため。枠が
/// 変わると、縦書きのページ送りでは全ページを分割し直すことになる。
class ReaderFrame extends StatelessWidget {
  /// コンストラクタ。
  const ReaderFrame({
    required this.background,
    required this.controlsVisible,
    required this.controls,
    required this.content,
    required this.positionBar,
    required this.bottomGuardPercent,
    this.hiddenBottomBarHeight = 0,
    this.ink,
    this.readAloudBar,
    super.key,
  });

  /// 読み上げの操作と、位置バー・画面の左右の端との間隔。
  static const double readAloudBarMargin = 16;

  /// 読み上げの操作と、位置バーとの間隔。
  static const double readAloudBarGap = 8;

  /// 余白の色（本文の色調に合わせる。端末に合わせる場合は null）。
  final Color? background;

  /// 本文の文字の色（端末に合わせる場合は null）。
  ///
  /// 操作バーと、その下に隠れる本文との境目の線に使う。
  final Color? ink;

  /// 操作バーを出すか。
  final bool controlsVisible;

  /// 操作バー（題と、しおり・読み上げ・閲覧設定のボタン）。
  final PreferredSizeWidget controls;

  /// 本文。指の受け口ごと渡す。
  ///
  /// 枠は、上の余白も含めた領域をそのまま渡す（タップの場所の判定を、
  /// 画面の端から数えるため）。本文そのものは [ReaderContentInsets] で
  /// 包んで、端末の余白を避ける。
  final Widget content;

  /// 今のページ（位置）とシークバー。
  final Widget positionBar;

  /// 下の帯を、端末の下のバーの高さより広げたいときの高さ
  /// （画面の高さに対する割合、%）。
  ///
  /// 帯は端末の下のバーの高さより低くはならないので、広げないなら 0%。
  final int bottomGuardPercent;

  /// 隠れている下のバーのために空けておく高さ（useReaderSystemBars が返す）。
  ///
  /// 読書中はバーを隠していて、端末からは「下のバーは無い」と届く。
  /// 下の帯は、バーがまた出てくる場所として、この高さを空けておく。
  final double hiddenBottomBarHeight;

  /// 読み上げの操作（読み上げていなければ null）。
  final Widget? readAloudBar;

  @override
  Widget build(BuildContext context) {
    final guard = ReaderBottomGuard.heightOf(
      context,
      bottomGuardPercent,
      hiddenBarHeight: hiddenBottomBarHeight,
    );
    final readAloudBar = this.readAloudBar;
    return Scaffold(
      // 本文の色調に合わせて、余白の背景も同じ色にする
      backgroundColor: background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    content,
                    // 読み上げの操作は本文ではないので、指の受け口の外に重ねる
                    if (readAloudBar != null)
                      Positioned(
                        left: readAloudBarMargin,
                        right: readAloudBarMargin,
                        bottom: readAloudBarGap,
                        child: _SideInsets(child: readAloudBar),
                      ),
                  ],
                ),
              ),
              _SideInsets(child: positionBar),
              // 下の帯：戻る・ホームのボタンを押すときに、ページ送りや
              // シークバーに触れないようにする（帯の高さは設定で変えられる）
              SizedBox(
                height: guard,
                child: Stack(children: [ReaderBottomGuard(height: guard)]),
              ),
            ],
          ),
          if (controlsVisible)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _ControlsOverlay(controls: controls, ink: ink),
            ),
        ],
      ),
    );
  }
}

/// 本文の上の端に重ねて出す操作バー。
class _ControlsOverlay extends StatelessWidget {
  const _ControlsOverlay({required this.controls, required this.ink});

  final PreferredSizeWidget controls;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final edge = ink ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      // 操作バーは、端末の上の余白のぶんだけ自分で下がる
      height: controls.preferredSize.height + MediaQuery.paddingOf(context).top,
      child: DecoratedBox(
        // 本文と同じ色なので、下に隠れる本文との境目に線を引く
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: edge.withValues(alpha: 0.12)),
          ),
        ),
        child: controls,
      ),
    );
  }
}

/// 本文を、端末の余白（上と左右）を避けた内側に収める。
///
/// 下は避けない（[ReaderFrame] が、位置バーと下の帯を置くため）。
class ReaderContentInsets extends StatelessWidget {
  /// コンストラクタ。
  const ReaderContentInsets({required this.child, super.key});

  /// 本文。
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(bottom: false, child: child);
}

/// バーを、端末の左右の余白を避けた内側に収める。
class _SideInsets extends StatelessWidget {
  const _SideInsets({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SafeArea(top: false, bottom: false, child: child);
}
