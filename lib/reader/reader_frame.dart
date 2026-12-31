/// 読書画面の枠（フォークで追加）。
///
/// 本文・操作バー・位置バー・読み上げの操作を、どこに置くか。端末の余白
/// （欠き込み、状態バー、ナビゲーションバー）をどう避けるかは、ここで決める。
/// Web 小説の読書画面と手持ちの本の読書画面が同じ枠を使うので、2つの画面で
/// 配置が食い違わない。
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:novelty/reader/reader_insets.dart';

/// 読書画面の枠。
///
/// 読んでいる間は、本文（[content]）が画面いっぱいを使う。
/// 操作バーを出している間（[controlsVisible]）だけ、上に操作バー
/// （[controls]）を、下に位置バー（[positionBar]）を、本文に重ねて出す。
/// このとき読書画面は端末のバーも出すので（reader_system_bars.dart）、
/// 位置バーは端末のナビゲーションバーのすぐ上に置く。
/// 操作バーは上の端から、位置バーは下の端から、滑り出てくる。
///
/// 重ねて出すのは、出し入れで本文の枠を変えないため。枠が変わると、
/// 縦書きのページ送りでは全ページを分割し直すことになる。同じ理由で、
/// 本文には「端末のバーが隠れているときの余白」だけを見せる
/// （reader_insets.dart）。
///
/// 操作バーが本文にどこまで重なるかは、[ReaderOverlap] で本文へ知らせる。
/// 本文は、話の先頭にそのぶんの余白を入れておける。
class ReaderFrame extends HookWidget {
  /// コンストラクタ。
  const ReaderFrame({
    required this.background,
    required this.controlsVisible,
    required this.controls,
    required this.content,
    required this.positionBar,
    required this.positionBarHeight,
    this.ink,
    this.readAloudBar,
    this.readAloudBarHeight = 0,
    this.fitsContent = false,
    super.key,
  });

  /// 読み上げの操作と、画面の左右の端との間隔。
  static const double readAloudBarMargin = 16;

  /// 読み上げの操作と、その下のもの（位置バー、または画面の下の端）との間隔。
  static const double readAloudBarGap = 8;

  /// 画面の下に置く操作（読み上げの板とシークバー）の、いちばん広い幅。
  ///
  /// タブレットや横向きでは、画面いっぱいに伸ばさず、ここで止めて中央に
  /// そろえる。
  static const double toolsMaxWidth = 560;

  /// 操作バーと位置バーが、滑り出てくるのにかける時間。
  static const Duration revealDuration = Duration(milliseconds: 250);

  /// 操作バーと位置バーが、滑って消えるのにかける時間。
  static const Duration concealDuration = Duration(milliseconds: 200);

  /// 余白の色（本文の色調に合わせる。端末に合わせる場合は null）。
  final Color? background;

  /// 本文の文字の色（端末に合わせる場合は null）。
  ///
  /// 操作バー・位置バーと、その下に隠れる本文との境目の線に使う。
  final Color? ink;

  /// 操作バーと位置バーを出すか。
  final bool controlsVisible;

  /// 操作バー（題と、しおり・読み上げ・閲覧設定のボタン）。
  final PreferredSizeWidget controls;

  /// 本文。指の受け口ごと渡す。
  ///
  /// 枠は、画面いっぱいの領域をそのまま渡す（タップの場所の判定を、
  /// 画面の端から数えるため）。本文そのものは [ReaderContentInsets] で
  /// 包んで、端末の余白を避ける。
  final Widget content;

  /// 今のページ（位置）とシークバー。
  final Widget positionBar;

  /// 本文の下に場所を取って置く、読み上げの帯やボタン（置かなければ null）。
  ///
  /// ずっと出ているので、本文に重ねず、本文をその上で終わらせる。
  final Widget? readAloudBar;

  /// [readAloudBar] の高さ。
  ///
  /// 読み上げを始めても終えても同じ高さなら、本文の枠は動かない。
  final double readAloudBarHeight;

  /// [positionBar] の高さ。
  final double positionBarHeight;

  /// 操作バーを出している間、本文を縮めて、上下のバーの間に収めるか。
  ///
  /// 縦書きでは、列の頭と終わりがバーに隠れると文がつながらない。大きさの
  /// 計算はやり直さず、描いた本文を紙ごと縮めるので、ページの区切りと数は
  /// 変わらない。横書きは、スクロールで読めるので縮めない。
  final bool fitsContent;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final device = DeviceInsets(
      screen: media.size,
      padding: media.padding,
      viewPadding: media.viewPadding,
      systemGestureInsets: media.systemGestureInsets,
    );
    // 覚えている余白に、今届いている余白を足し込む
    final memory = useRef(ReaderInsets.first(device));
    final insets = memory.value = memory.value.observed(device);

    // 本文には、端末のバーが隠れているときの余白だけを見せる
    final readingMedia = media.copyWith(
      padding: insets.reading.padding,
      viewPadding: insets.reading.viewPadding,
      systemGestureInsets: insets.reading.systemGestureInsets,
    );
    // 操作バーと位置バーには、端末のバーが出ているときの余白を見せる。
    // 端末のバーが出てくる前から、出たあとの場所に置いておける
    final chromeMedia = media.copyWith(
      padding: insets.chrome,
      viewPadding: insets.chrome,
    );

    final readAloudBar = this.readAloudBar;
    final ground = background ?? Theme.of(context).scaffoldBackgroundColor;
    final edge = (ink ?? Theme.of(context).colorScheme.onSurface).withValues(
      alpha: 0.12,
    );

    final reveal = _useReveal(context, visible: controlsVisible);
    final overlapTop = insets.controlsOverlap(
      controlsHeight: controls.preferredSize.height,
    );

    return Scaffold(
      // 本文の色調に合わせて、余白の背景も同じ色にする
      backgroundColor: background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MediaQuery(
            data: readingMedia,
            child: ReaderOverlap(
              top: overlapTop,
              fit: fitsContent
                  ? ReaderContentFit(
                      shown: reveal.motion,
                      top: overlapTop,
                      // 位置バーが出てくると、読み上げの板も同じだけ上がる
                      bottom: math.max(
                        0,
                        insets.chrome.bottom +
                            positionBarHeight -
                            insets.reading.padding.bottom,
                      ),
                    )
                  : null,
              bottom: readAloudBar == null
                  ? 0
                  : readAloudBarHeight + readAloudBarGap * 2,
              child: content,
            ),
          ),
          // 下の端に重ねるもの。下から、位置バー、読み上げの操作
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MediaQuery(
              data: chromeMedia,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 読み上げの操作は本文ではないので、指の受け口の外に置く
                  if (readAloudBar != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        readAloudBarMargin,
                        0,
                        readAloudBarMargin,
                        readAloudBarGap,
                      ),
                      child: _SideInsets(
                        child: SizedBox(
                          height: readAloudBarHeight,
                          child: readAloudBar,
                        ),
                      ),
                    ),
                  Stack(
                    alignment: Alignment.bottomCenter,
                    fit: StackFit.passthrough,
                    children: [
                      // 読んでいる間に空けておく高さ。位置バーがこれより高く
                      // 出てきたら、読み上げの操作を押し上げる
                      SizedBox(height: insets.reading.padding.bottom),
                      _Reveal(
                        visible: controlsVisible,
                        from: _Edge.bottom,
                        child: _PositionBarOverlay(
                          // 端末のナビゲーションバーのすぐ上に置く
                          bottom: insets.chrome.bottom,
                          ground: ground,
                          edge: edge,
                          child: positionBar,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: MediaQuery(
              data: chromeMedia,
              child: _Reveal(
                visible: controlsVisible,
                from: _Edge.top,
                child: _ControlsOverlay(controls: controls, edge: edge),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 出し入れの動き。[visible] に合わせて、0（隠す）と 1（出す）の間を進む。
///
/// 操作バー・位置バーと、本文を縮める動きの足並みをそろえるため、同じものを
/// 使う。
({AnimationController controller, Animation<double> motion}) _useReveal(
  BuildContext context, {
  required bool visible,
}) {
  // 端末でアニメーションを止めていれば、動かさずに出し入れする
  final still = MediaQuery.disableAnimationsOf(context);
  final controller = useAnimationController(
    duration: ReaderFrame.revealDuration,
    reverseDuration: ReaderFrame.concealDuration,
    initialValue: visible ? 1 : 0,
  );
  useEffect(() {
    if (still) {
      controller.value = visible ? 1 : 0;
    } else if (visible) {
      unawaited(controller.forward());
    } else {
      unawaited(controller.reverse());
    }
    return null;
  }, [visible, still]);
  // 出るときは減速して止まり、消えるときはその逆（加速して去る）
  final motion = useMemoized(
    () => CurvedAnimation(parent: controller, curve: Curves.easeOutCubic),
    [controller],
  );
  useEffect(() => motion.dispose, [motion]);
  return (controller: controller, motion: motion);
}

/// 画面の端（[_Reveal] で、中身が出てくる側）。
enum _Edge { top, bottom }

/// 出すときに画面の端の外から滑り出し、隠すときに端へ滑って消える部品。
///
/// 高さを少しずつ変え、中身は端と反対の側をそろえて置く。中身が端の外から
/// 出てくるように見える。場所の取り方も一緒に変わるので、上に載っている
/// もの（読み上げの操作）は押し上げられて動く。消えきったら、中身を外す。
class _Reveal extends HookWidget {
  const _Reveal({
    required this.visible,
    required this.from,
    required this.child,
  });

  final bool visible;
  final _Edge from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final (:controller, :motion) = _useReveal(context, visible: visible);
    // 消えきったら、中身を外す
    final gone = useListenableSelector(
      controller,
      () => controller.isDismissed,
    );
    if (gone && !visible) return const SizedBox.shrink();

    return SizeTransition(
      sizeFactor: motion,
      // 中身の、端と反対の側を枠にそろえる
      alignment: switch (from) {
        _Edge.top => Alignment.bottomCenter,
        _Edge.bottom => Alignment.topCenter,
      },
      // 消えていく間は、触っても反応させない（下の本文にも届かせない）
      child: AbsorbPointer(
        absorbing: !visible,
        // 高さだけを変える。幅は、いつも画面の幅いっぱい
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// 本文の上の端に重ねて出す操作バー。
class _ControlsOverlay extends StatelessWidget {
  const _ControlsOverlay({required this.controls, required this.edge});

  final PreferredSizeWidget controls;
  final Color edge;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // 操作バーは、端末の状態バーのぶんだけ自分で下がる
      height: controls.preferredSize.height + MediaQuery.paddingOf(context).top,
      child: DecoratedBox(
        // 本文と同じ色なので、下に隠れる本文との境目に線を引く
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: edge)),
        ),
        child: controls,
      ),
    );
  }
}

/// 本文の下の端に重ねて出す位置バー。
class _PositionBarOverlay extends StatelessWidget {
  const _PositionBarOverlay({
    required this.bottom,
    required this.ground,
    required this.edge,
    required this.child,
  });

  /// 位置バーの下に空ける高さ（端末のナビゲーションバーが出てくる所）。
  final double bottom;
  final Color ground;
  final Color edge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // 下に隠れる本文が透けないよう、端末のナビゲーションバーの下まで塗る
    return Material(
      color: ground,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: edge)),
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: _SideInsets(
            // 地の色は画面の幅いっぱいに塗り、シークバーだけ幅を抑える
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: ReaderFrame.toolsMaxWidth,
                ),
                child: SizedBox(width: double.infinity, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 操作バーが本文に重なる高さ（枠が本文へ知らせる）。
///
/// 操作バーは本文の上に重ねて出すので、話の先頭の数行は、スクロールでは
/// 操作バーの下から出せない。本文は、話の先頭にこの高さぶんの余白を
/// 入れておく。読み進めれば余白は流れていくので、画面はいっぱいに使える。
///
/// 高さは、枠が最初に本文を置く時点で決まっている（読み込みのあとで
/// 本文を動かさない）。
class ReaderOverlap extends InheritedWidget {
  /// コンストラクタ。
  const ReaderOverlap({
    required this.top,
    required super.child,
    this.bottom = 0,
    this.fit,
    super.key,
  });

  /// 操作バーを出したときの、本文の縮め方（縮めなければ null）。
  final ReaderContentFit? fit;

  /// 操作バーを出したとき、本文（[ReaderContentInsets] の内側）の上の端から
  /// 重なる高さ。
  final double top;

  /// 読み上げ中の帯のために、本文の下に空ける高さ。
  final double bottom;

  /// 読み上げ中の帯のために、本文の下に空ける高さ。読書画面の枠の外では 0。
  static double bottomOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReaderOverlap>()?.bottom ?? 0;

  /// 本文の上の端から、操作バーが重なる高さ。読書画面の枠の外では 0。
  static double topOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReaderOverlap>()?.top ?? 0;

  @override
  bool updateShouldNotify(ReaderOverlap oldWidget) =>
      top != oldWidget.top ||
      bottom != oldWidget.bottom ||
      fit != oldWidget.fit;
}

/// 本文を、端末の余白を避けた内側に収める。
///
/// 枠が本文に見せる余白は、端末のバーが隠れているときのもの。端末のバーが
/// 出入りしても変わらないので、本文は動かない。読み上げ中は、帯に隠れない
/// よう、下をそのぶん空ける。
class ReaderContentInsets extends StatelessWidget {
  /// コンストラクタ。
  const ReaderContentInsets({required this.child, super.key});

  /// 本文。
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: ReaderOverlap.bottomOf(context)),
      child: _FittedContent(
        fit: context
            .dependOnInheritedWidgetOfExactType<ReaderOverlap>()
            ?.fit,
        child: child,
      ),
    ),
  );
}

/// 操作バーを出したときの、本文の縮め方。
@immutable
class ReaderContentFit {
  /// コンストラクタ。
  const ReaderContentFit({
    required this.shown,
    required this.top,
    required this.bottom,
  });

  /// 操作バーの出具合（0 で隠れ、1 で出きる）。
  final Animation<double> shown;

  /// 出きったとき、本文の上の端から隠れる高さ。
  final double top;

  /// 出きったとき、本文の下の端から隠れる高さ。
  final double bottom;

  @override
  bool operator ==(Object other) =>
      other is ReaderContentFit &&
      other.shown == shown &&
      other.top == top &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(shown, top, bottom);
}

/// 本文を、描く大きさだけ縮めて、上下のバーの間に収める。
///
/// 本文に渡す枠の大きさは変えない。指の場所から文字を探す計算は、描いた
/// 場所をもとにするので、縮めている間もたたいた文字に当たる。
class _FittedContent extends StatelessWidget {
  const _FittedContent({required this.fit, required this.child});

  final ReaderContentFit? fit;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final fit = this.fit;
      final height = box.maxHeight;
      final room = height - (fit?.top ?? 0) - (fit?.bottom ?? 0);
      return AnimatedBuilder(
        animation: fit?.shown ?? kAlwaysDismissedAnimation,
        child: child,
        builder: (context, child) {
          final shown = fit == null || room <= 0 ? 0.0 : fit.shown.value;
          final scale = lerpDouble(1, room / height, shown)!;
          return Transform(
            transform: Matrix4.identity()
              ..translateByDouble(
                box.maxWidth * (1 - scale) / 2,
                (fit?.top ?? 0) * shown,
                0,
                1,
              )
              ..scaleByDouble(scale, scale, 1, 1),
            child: child,
          );
        },
      );
    },
  );
}

/// バーを、端末の左右の余白を避けた内側に収める。
class _SideInsets extends StatelessWidget {
  const _SideInsets({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SafeArea(top: false, bottom: false, child: child);
}
