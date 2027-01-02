/// 読み上げを始めるボタンと、読み上げ中の板の、寸法と位置の計算。
///
/// 部品（Widget）はここの値を名前で呼ぶだけにし、大きさを変えるときは
/// このファイルだけを直す。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 始めるボタンの文字。ボタンの幅も、この長さから決まる。
const String readAloudStartText = '読み上げ';

/// 始めるボタンの文字の、左右の余白。
const EdgeInsets readAloudStartTextPadding = EdgeInsets.only(
  left: NoveltySpace.s,
  right: NoveltySpace.l,
);

/// 始めるボタンと板の、ひとそろいの寸法。
///
/// 狭い画面用の [compact] と、広い画面用の [roomy] がある。
@immutable
class ReadAloudBarSizes {
  const ReadAloudBarSizes._({
    required this.startMinWidth,
    required this.startHeight,
    required this.startFontSize,
    required this.discSize,
    required this.playIconSize,
    required this.toolsHeight,
    required this.toolButtonHeight,
    required this.toolFontSize,
    required this.toolIconSize,
    required this.sentenceFontSize,
  });

  /// 画面の空きから、どちらの寸法を使うかを決める。
  factory ReadAloudBarSizes.of(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= roomyBreakpoint
      ? roomy
      : compact;

  /// これ以上の空きが縦にも横にもあれば、広い画面とみなす。
  ///
  /// 端末の種類ではなく、アプリが使える大きさで決める（分割した画面や、
  /// Windows の小さな窓は狭い画面になる）。横向きのスマホは幅だけが広く、
  /// 板を高くすると本文が減るので、縦の空きも見る。600 は、Material Design が
  /// タブレットの縦向きから使う区切り。
  static const double roomyBreakpoint = 600;

  /// 狭い画面用。
  ///
  /// 円盤の 48 は、指で押せる大きさとして Android が勧める下限。
  static const compact = ReadAloudBarSizes._(
    startMinWidth: 200,
    startHeight: 56,
    startFontSize: 18,
    discSize: 48,
    playIconSize: 28,
    toolsHeight: 52,
    toolButtonHeight: 36,
    toolFontSize: 14,
    toolIconSize: 24,
    sentenceFontSize: 14,
  );

  /// 広い画面用。離して持つことが多いので、狭い画面用よりひと回り大きい。
  static const roomy = ReadAloudBarSizes._(
    startMinWidth: 240,
    startHeight: 64,
    startFontSize: 22,
    discSize: 56,
    playIconSize: 36,
    toolsHeight: 64,
    toolButtonHeight: 44,
    toolFontSize: 16,
    toolIconSize: 28,
    sentenceFontSize: 16,
  );

  /// 板のいちばん上に引く、進み具合の線の太さ。
  static const double progressHeight = 3;

  /// 進み具合の線と、今の文の間。
  static const double sentenceTop = 7;

  /// 今の文の行の高さ（文字の大きさの何倍か）。
  static const double sentenceLineHeight = 1.4;

  /// 板の操作の列の、左の余白。
  static const double toolsLeft = NoveltySpace.s;

  /// 始めるボタンの、いちばん狭い幅。
  final double startMinWidth;

  /// 始めるボタンの高さ。
  final double startHeight;

  /// 始めるボタンの文字の大きさ。
  final double startFontSize;

  /// 金の円盤（再生・一時停止）の大きさ。押せる範囲も同じ。
  final double discSize;

  /// 円盤の中の印の大きさ。始めるボタンと板で同じにし、開くときに
  /// 大きさが変わって見えないようにする。
  final double playIconSize;

  /// 板の操作の列の高さ。
  final double toolsHeight;

  /// 速さ・よみがなを修正のボタンの高さ。
  final double toolButtonHeight;

  /// 速さ・よみがなを修正の文字の大きさ。
  final double toolFontSize;

  /// 30秒戻す・終えるの印の大きさ。
  final double toolIconSize;

  /// 今の文の文字の大きさ。
  final double sentenceFontSize;

  /// 始めるボタンの端から円盤までの余白（上下と左を同じにそろえる）。
  double get discInset => (startHeight - discSize) / 2;

  /// 今の文（1行ぶん）の高さ。端末の文字の大きさに合わせる。
  double sentenceHeight(TextScaler textScaler) {
    final lineHeight =
        textScaler.scale(sentenceFontSize) * sentenceLineHeight;
    // 端数を切り上げ、行の下の端が欠けないように 1 足す
    return lineHeight.ceilToDouble() + 1;
  }

  /// 板の高さ。上から、進み具合の線・今の文・操作の列。
  double panelHeight(TextScaler textScaler) =>
      progressHeight + sentenceTop + sentenceHeight(textScaler) + toolsHeight;

  /// 始めるボタンの大きさ。板が開くときの、最初の形にもなる。
  ///
  /// 幅は [text] の長さと端末の文字の大きさに合わせて伸び、[maxWidth] で
  /// 止まる。
  Size startButtonSize({
    required TextScaler textScaler,
    required double maxWidth,
    String text = readAloudStartText,
  }) {
    final iconWidth = discInset + discSize;
    // 日本語の1文字は、文字の大きさとほぼ同じ幅になる
    final textWidth = textScaler.scale(startFontSize) * text.length;
    // 文字の幅は見積もりなので、縮まないためのゆとりを足す
    const textSpare = NoveltySpace.l;
    final labelWidth =
        textWidth + readAloudStartTextPadding.horizontal + textSpare;
    final width = math.max(startMinWidth, iconWidth + labelWidth);
    return Size(math.min(maxWidth, width), startHeight);
  }
}

/// 読み上げの板とボタンのために空ける高さ。
///
/// 読み上げていない間も同じ高さを空けておき、読み上げを始めても本文の枠が
/// 動かないようにする（縦書きのページ送りでは、枠が変わると全ページを
/// 分割し直すことになる）。
double readAloudBandHeight(BuildContext context) => ReadAloudBarSizes.of(
  context,
).panelHeight(MediaQuery.textScalerOf(context));

/// 始めるボタンが板に開くときの、部品の位置。
///
/// 位置はどれも、開ききった板の左上から測る。
@immutable
class ReadAloudOpeningLayout {
  /// コンストラクタ。
  const ReadAloudOpeningLayout({
    required this.sizes,
    required this.button,
    required this.panel,
  });

  /// 寸法。
  final ReadAloudBarSizes sizes;

  /// 始めるボタンの大きさ。
  final Size button;

  /// 開ききった板の大きさ。
  final Size panel;

  /// 始めるボタンの左の端（ボタンは板の真ん中にある）。
  double get buttonLeft => (panel.width - button.width) / 2;

  /// 始めるボタンの文字の左の端（円盤のすぐ右）。
  double get labelLeft => buttonLeft + sizes.discInset + sizes.discSize;

  /// 始めるボタンの文字に使える幅（円盤の右から、ボタンの右の端まで）。
  double get labelWidth => buttonLeft + button.width - labelLeft;

  /// 始めるボタンの中での、円盤の真ん中。波紋もここから広がる。
  Offset get discInButton => Offset(
    buttonLeft + sizes.discInset + sizes.discSize / 2,
    panel.height / 2,
  );

  /// 板の中での、円盤の真ん中。
  Offset get discInPanel => Offset(
    ReadAloudBarSizes.toolsLeft + sizes.discSize / 2,
    panel.height - sizes.toolsHeight / 2,
  );

  /// 円盤が転がり始める場所の、落ち着く場所からの隔たり。
  Offset get discTravel => discInButton - discInPanel;
}
