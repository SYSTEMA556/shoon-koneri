import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_layout.dart';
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

  final Animation<double> open;

  /// 浮かび上がり始める、開き具合。
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: open,
    child: child,
    builder: (context, child) {
      final t = Interval(from, from + 0.32).transform(open.value);
      final spring = Curves.easeOutBack.transform(t);
      return Opacity(
        opacity: Curves.easeOut.transform(t),
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - spring)),
          child: Transform.scale(scale: 0.8 + 0.2 * spring, child: child),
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

  final Animation<double> open;

  /// 転がり始める場所（落ち着く場所からの隔たり）。
  final Offset travel;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: open,
    child: child,
    builder: (context, child) {
      final left =
          1 -
          const Interval(
            0.04,
            0.66,
            curve: Curves.easeInOutCubic,
          ).transform(open.value);
      return Transform.translate(
        offset: travel * left,
        child: Transform.rotate(angle: 2 * math.pi * left, child: child),
      );
    },
  );
}

/// 円盤のあった所から広がって消える、金の波紋。
class ReadAloudRipplePainter extends CustomPainter {
  ReadAloudRipplePainter({required this.open, required this.center})
    : super(repaint: open);

  final Animation<double> open;
  final Offset center;

  @override
  void paint(Canvas canvas, Size size) {
    // 2つの輪を、少しずらして広げる
    for (final (from, strength) in const [(0.0, 0.34), (0.16, 0.22)]) {
      final t = Interval(from, from + 0.7).transform(open.value);
      if (t == 0 || t == 1) continue;
      canvas.drawCircle(
        center,
        readAloudDiscSize / 2 + size.width * 0.8 * Curves.easeOut.transform(t),
        Paint()
          ..color = NoveltyStage.accent.withValues(alpha: strength * (1 - t))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 + 22 * t,
      );
    }
  }

  @override
  bool shouldRepaint(ReadAloudRipplePainter oldDelegate) =>
      open != oldDelegate.open || center != oldDelegate.center;
}
