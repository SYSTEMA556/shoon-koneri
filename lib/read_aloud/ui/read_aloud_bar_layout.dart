import 'dart:math' as math;

import 'package:flutter/material.dart';

const double readAloudSentenceFontSize = 14;
const double readAloudSentenceLineHeight = 1.4;

// 板の中の寸法。上から、進み具合の線・今の文・操作の列
const double readAloudProgressHeight = 3;
const double readAloudSentenceTop = 7;
const double readAloudToolsHeight = 52;
const double readAloudToolsLeft = 8;
const double readAloudTouchSize = 48;

// 金の円盤（再生・一時停止）の大きさと、始めるボタンの中での左の余白
const double readAloudDiscSize = 44;
const double readAloudDiscInset = 6;

/// 今の文（1行ぶん）の高さ。端末の文字の大きさに合わせる。
double readAloudSentenceHeight(BuildContext context) {
  final size = MediaQuery.textScalerOf(context).scale(readAloudSentenceFontSize);
  return (size * readAloudSentenceLineHeight).ceilToDouble() + 1;
}

/// 読み上げの板とボタンのために空ける高さ。
///
/// 読み上げていない間も同じ高さを空けておき、読み上げを始めても本文の枠が
/// 動かないようにする（縦書きのページ送りでは、枠が変わると全ページを
/// 分割し直すことになる）。
double readAloudBandHeight(BuildContext context) =>
    readAloudProgressHeight + readAloudSentenceTop + readAloudSentenceHeight(context) + readAloudToolsHeight;

bool _isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).shortestSide >= 600;

double readAloudStartFontSize(BuildContext context) => _isWide(context) ? 22 : 18;

/// 始めるボタンの大きさ。板が開くときの、最初の形にもなる。
Size readAloudStartButtonSize(BuildContext context, double maxWidth) {
  final wide = _isWide(context);
  final text = MediaQuery.textScalerOf(context).scale(readAloudStartFontSize(context));
  final needed = readAloudDiscInset + readAloudDiscSize + text * 4 + 40;
  return Size(
    math.min(maxWidth, math.max(wide ? 240 : 200, needed)),
    wide ? 64 : 56,
  );
}
