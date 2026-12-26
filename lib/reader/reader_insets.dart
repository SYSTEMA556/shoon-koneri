/// 読書画面が覚えておく、端末の余白（フォークで追加）。
///
/// 読書画面は、読んでいる間は端末のバー（状態バー・ナビゲーションバー）を
/// 隠し、操作バーを出している間は端末のバーも出す。端末は、バーが出入り
/// するたびに余白を知らせ直してくる。それをそのまま使うと、操作バーを出す
/// たびに本文が動き、縦書きのページ送りでは全ページを分割し直すことになる。
///
/// そこで、届いた余白から次の2つを覚えておく。
/// - 本文の余白：端末のバーが隠れているときの余白。辺ごとに、届いた中で
///   いちばん小さい値。欠き込みのように、いつも避ける所だけが残る
/// - 操作バーの余白：端末のバーが出ているときに、バーが取っている所。
///   辺ごとに、届いた中でいちばん大きい値
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 端末から届いた余白（1回ぶん）。
@immutable
class DeviceInsets {
  /// コンストラクタ。
  const DeviceInsets({
    required this.screen,
    this.padding = EdgeInsets.zero,
    this.viewPadding = EdgeInsets.zero,
    this.systemGestureInsets = EdgeInsets.zero,
  });

  /// 画面の大きさ。
  final Size screen;

  /// 端末の部品や欠き込みに隠れる所（MediaQuery の padding）。
  final EdgeInsets padding;

  /// 端末の部品や欠き込みがある所（MediaQuery の viewPadding）。
  final EdgeInsets viewPadding;

  /// 端末がジェスチャーを受け取る所（MediaQuery の systemGestureInsets）。
  final EdgeInsets systemGestureInsets;

  /// 端末のバーが取っている所。操作バーと位置バーは、ここを避けて置く。
  ///
  /// 下は、ボタンの帯とジェスチャーの領域の大きいほう。左右のジェスチャーの
  /// 領域（戻る操作）は、バーの置き場所には関わらないので入れない。
  EdgeInsets get _bars => EdgeInsets.fromLTRB(
    padding.left,
    padding.top,
    padding.right,
    math.max(viewPadding.bottom, systemGestureInsets.bottom),
  );

  // 辺ごとに、小さいほうを取る
  DeviceInsets _leastOf(DeviceInsets other) => DeviceInsets(
    screen: screen,
    padding: _pick(padding, other.padding, math.min),
    viewPadding: _pick(viewPadding, other.viewPadding, math.min),
    systemGestureInsets: _pick(
      systemGestureInsets,
      other.systemGestureInsets,
      math.min,
    ),
  );
}

/// 読書画面が覚えている端末の余白。
@immutable
class ReaderInsets {
  const ReaderInsets._({required this.reading, required this.chrome});

  /// 最初に届いた余白から始める（本文にも操作バーにも、そのまま使う）。
  ReaderInsets.first(DeviceInsets insets)
    : this._(reading: insets, chrome: insets._bars);

  /// 本文の余白（端末のバーが隠れているときの余白）。
  final DeviceInsets reading;

  /// 操作バーの余白（端末のバーが出ているときに、バーが取っている所）。
  final EdgeInsets chrome;

  /// 操作バーを出したとき、本文の上の端から重なる高さ。
  ///
  /// [controlsHeight] は、操作バーそのものの高さ（状態バーのぶんを除く）。
  /// 本文は、話の先頭にこの高さぶんの余白を入れておく。先頭の数行が、
  /// 操作バーの下に隠れたままにならない。
  ///
  /// 本文が自分で避けている上の余白（[reading]）は引く。開いた直後は
  /// 端末のバーがまだ出ていて、本文は状態バーのぶん下がっている。そのぶん
  /// 重なりは小さい。端末のバーが隠れて本文が上へ広がると、同じだけ
  /// 重なりが大きくなるので、先頭の行の画面上の位置は変わらない。
  double controlsOverlap({required double controlsHeight}) =>
      math.max(0, chrome.top + controlsHeight - reading.padding.top);

  /// 新しく届いた余白を足し込む。
  ///
  /// 本文の余白は減る向きにだけ、操作バーの余白は増える向きにだけ変える。
  /// 画面の大きさが変わったら（向きを変えたら）、届いた余白から覚え直す。
  ReaderInsets observed(DeviceInsets insets) {
    if (insets.screen != reading.screen) return ReaderInsets.first(insets);
    return ReaderInsets._(
      reading: reading._leastOf(insets),
      chrome: _pick(chrome, insets._bars, math.max),
    );
  }
}

/// 画面の下の端の、触っても何も起きない領域の高さ。
///
/// 画面の高さ（[screenHeight]）の [percent]%（0〜25% に収める）。
double bottomGuardHeight({
  required double screenHeight,
  required int percent,
}) => screenHeight * percent.clamp(0, 25) / 100;

// 辺ごとに、[choose] で選んだほうを取る
EdgeInsets _pick(
  EdgeInsets a,
  EdgeInsets b,
  double Function(double, double) choose,
) => EdgeInsets.fromLTRB(
  choose(a.left, b.left),
  choose(a.top, b.top),
  choose(a.right, b.right),
  choose(a.bottom, b.bottom),
);
