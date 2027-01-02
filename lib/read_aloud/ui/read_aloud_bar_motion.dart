/// 始めるボタンが板に開くときの、部品の動き。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 板が開くとき、[from] から順に、下から弾んで浮かび上がる部品。
class ReadAloudArrival extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudArrival({
    required this.open,
    required this.from,
    required this.child,
    super.key,
  });

  /// 浮かび上がるのにかける長さ（開く動き全体を 1 とする）。
  static const double _duration = 0.32;

  /// 浮かび上がり始めの、落ち着く場所からの下がり。
  static const double _rise = 14;

  /// 浮かび上がり始めの大きさ（1 で元の大きさ）。
  static const double _startScale = 0.8;

  /// 開き具合（0 で始めるボタンの形、1 で開ききった板）。
  final Animation<double> open;

  /// 浮かび上がり始める、開き具合。
  final double from;

  /// 浮かび上がる部品。
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: open,
    child: child,
    builder: (context, child) {
      final t = Interval(from, from + _duration).transform(open.value);
      final spring = Curves.easeOutBack.transform(t);
      return Opacity(
        opacity: Curves.easeOut.transform(t),
        child: Transform.translate(
          offset: Offset(0, _rise * (1 - spring)),
          child: Transform.scale(
            scale: _startScale + (1 - _startScale) * spring,
            child: child,
          ),
        ),
      );
    },
  );
}

/// 始めるボタンの中の場所から、板の左端へ、硬貨のように転がる円盤。
class ReadAloudRollingDisc extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudRollingDisc({
    required this.open,
    required this.travel,
    required this.child,
    super.key,
  });

  /// 板が伸び始めてすぐ転がり始め、伸びきる頃に止まる。
  static const Curve _roll = Interval(
    0.04,
    0.66,
    curve: Curves.easeInOutCubic,
  );

  static const double _oneTurn = 2 * math.pi;

  /// 開き具合（0 で始めるボタンの形、1 で開ききった板）。
  final Animation<double> open;

  /// 転がり始める場所（落ち着く場所からの隔たり）。
  final Offset travel;

  /// 転がす円盤。
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: open,
    child: child,
    builder: (context, child) {
      final remaining = 1 - _roll.transform(open.value);
      return Transform.translate(
        offset: travel * remaining,
        child: Transform.rotate(angle: _oneTurn * remaining, child: child),
      );
    },
  );
}

/// 波紋の輪1つの、ある瞬間の見た目。
typedef ReadAloudRippleLook = ({
  double radius,
  double strokeWidth,
  double opacity,
});

/// 円盤から広がって消える、波紋の輪1つ。
@immutable
class ReadAloudRippleRing {
  /// コンストラクタ。
  const ReadAloudRippleRing({required this.delay, required this.opacity});

  /// 出てから消えるまでの長さ（開く動き全体を 1 とする）。
  static const double _duration = 0.7;

  /// 広がる幅（板の幅を 1 とする）。
  static const double _spread = 0.8;

  /// 出たときの線の太さ。
  static const double _startStrokeWidth = 4;

  /// 消えるときの線の太さ。
  static const double _endStrokeWidth = 26;

  /// 出始める、開き具合。
  final double delay;

  /// 出たときの濃さ。
  final double opacity;

  /// 開き具合が [open] のときの見た目。まだ出ていない・もう消えたなら null。
  ReadAloudRippleLook? lookAt(
    double open, {
    required double discSize,
    required double panelWidth,
  }) {
    final t = Interval(delay, delay + _duration).transform(open);
    if (t == 0 || t == 1) return null;
    final spread = panelWidth * _spread * Curves.easeOut.transform(t);
    return (
      radius: discSize / 2 + spread,
      strokeWidth:
          _startStrokeWidth + (_endStrokeWidth - _startStrokeWidth) * t,
      opacity: opacity * (1 - t),
    );
  }
}

/// 円盤のあった所から広がって消える、金の波紋。
///
/// 輪は開く間じゅう形が変わるが、部品の組み立て（build）と配置（layout）は
/// 変わらない。`repaint` に [open] を渡し、描画（paint）だけをやり直す。
/// 中心の [center] は配置が決まったあとに受け取るので、[paint] では [open] と
/// 板の大きさだけから輪の見た目を求める。
class ReadAloudRipplePainter extends CustomPainter {
  /// コンストラクタ。
  ReadAloudRipplePainter({
    required this.open,
    required this.center,
    required this.discSize,
  }) : super(repaint: open);

  /// 2つの輪を、少しずらして広げる。
  static const _rings = [
    ReadAloudRippleRing(delay: 0, opacity: 0.34),
    ReadAloudRippleRing(delay: 0.16, opacity: 0.22),
  ];

  /// 開き具合（0 で始めるボタンの形、1 で開ききった板）。
  final Animation<double> open;

  /// 波紋の中心（始めるボタンの中での、円盤の真ん中）。
  final Offset center;

  /// 円盤の大きさ。輪は、円盤のふちから広がる。
  final double discSize;

  @override
  void paint(Canvas canvas, Size size) {
    for (final ring in _rings) {
      final look = ring.lookAt(
        open.value,
        discSize: discSize,
        panelWidth: size.width,
      );
      if (look == null) continue;
      canvas.drawCircle(
        center,
        look.radius,
        Paint()
          ..color = NoveltyStage.accent.withValues(alpha: look.opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = look.strokeWidth,
      );
    }
  }

  @override
  bool shouldRepaint(ReadAloudRipplePainter oldDelegate) =>
      open != oldDelegate.open ||
      center != oldDelegate.center ||
      discSize != oldDelegate.discSize;
}
