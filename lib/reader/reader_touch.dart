/// 読書画面で、指の動きを操作に置き換える規則（フォークで追加）。
///
/// 端末の機能にも画面の部品にも触らない純粋な Dart で、テストで振る舞いを
/// 固定している。指の動きの記録（[TouchTrace]）は
/// `reader_touch_session.dart` が組み立て、ここでは「それが何の操作か」と
/// 「操作のあと、まわりの表示がどうなるか」だけを決める。
library;

import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart' show immutable;
import 'package:novelty/reader/reader_appearance.dart';

/// 指が触れてから離れるまでの記録。
///
/// スクロールやボタンなど、ほかの部品が受け取らなかったものだけが記録になる。
@immutable
class TouchTrace {
  /// コンストラクタ。
  const TouchTrace({
    required this.down,
    required this.up,
    required this.travel,
    required this.held,
    this.contentWasMoving = false,
  });

  /// 触れた場所（判定の枠の左上からの位置）。
  final Offset down;

  /// 離した場所。
  final Offset up;

  /// 触れた場所から最も離れたときの距離。
  final double travel;

  /// 触れていた時間。
  final Duration held;

  /// 触れたとき、本文が指で流した勢いで動いていたか。
  final bool contentWasMoving;

  /// 触れた場所から離した場所までの動き。
  Offset get delta => up - down;
}

/// 指の動きが表す、読書画面の操作。
enum ReaderIntent {
  /// 何もしない。
  none,

  /// 操作バーの表示を切り替える。
  menu,

  /// 次のページへ。
  next,

  /// 前のページへ。
  previous,

  /// 今見ている所にしおりを挟む。
  pin,
}

/// 読書画面の、本文のまわりの表示の状態。
///
/// 書き換えるのは [reduceReaderChrome] だけ。
@immutable
class ReaderChrome {
  /// コンストラクタ。本文に集中できるよう、初めは隠しておく。
  const ReaderChrome({this.controlsVisible = false});

  /// 操作バー（上のバーと、下の位置表示の操作）を出しているか。
  final bool controlsVisible;

  @override
  bool operator ==(Object other) =>
      other is ReaderChrome && other.controlsVisible == controlsVisible;

  @override
  int get hashCode => controlsVisible.hashCode;

  @override
  String toString() => 'ReaderChrome(controlsVisible: $controlsVisible)';
}

/// [chrome] が、操作 [intent] のあとどうなるかを返す。
///
/// 表示を変えるのはメニューの操作だけ。ページ送りとしおりは、表示の状態ではなく
/// 外への働きかけなので、画面の側が実行する。
ReaderChrome reduceReaderChrome(ReaderChrome chrome, ReaderIntent intent) =>
    switch (intent) {
      ReaderIntent.menu => ReaderChrome(
        controlsVisible: !chrome.controlsVisible,
      ),
      ReaderIntent.none ||
      ReaderIntent.next ||
      ReaderIntent.previous ||
      ReaderIntent.pin => chrome,
    };

/// タップ・長押しとみなす境目。
@immutable
class ReaderTouchRules {
  /// コンストラクタ。
  const ReaderTouchRules({
    this.tapSlop = 18,
    this.longPress = const Duration(milliseconds: 500),
  });

  /// ここまでの動きは「動かしていない」とみなす距離。
  ///
  /// スクロールの部品が指を受け取り始める距離と同じ値を渡す。
  final double tapSlop;

  /// これ以上動かさずに押していたら長押し。
  final Duration longPress;

  /// 動かさずに [held] だけ押していれば、長押し。
  bool isLongPress({required double travel, required Duration held}) =>
      travel <= tapSlop && held >= longPress;
}

/// [trace] が読書画面の何の操作かを決める。
///
/// [size] は判定の枠の大きさ、[zones] はページボタンの設定（無効なら null）。
/// しおりを挟めない画面では [canPin] を false にする（長押しもタップになる）。
///
/// 1. 動いている本文を止めるためのタッチは、何もしない。
/// 2. 動かしていなければ、長押しはしおり、それ以外は触れた場所の操作。
/// 3. 動かしていれば、動いた向きのページ送り（[swipeIntent]）。
ReaderIntent resolveReaderTouch(
  TouchTrace trace, {
  required Size size,
  required TapZoneConfig? zones,
  required bool isVertical,
  bool canPin = true,
  ReaderTouchRules rules = const ReaderTouchRules(),
}) {
  if (trace.contentWasMoving) return ReaderIntent.none;

  if (trace.travel <= rules.tapSlop) {
    if (canPin && rules.isLongPress(travel: trace.travel, held: trace.held)) {
      return ReaderIntent.pin;
    }
    final action =
        zones?.actionAt(trace.down, size, isVertical: isVertical) ??
        TapAction.menu;
    return switch (action) {
      TapAction.menu => ReaderIntent.menu,
      TapAction.next => ReaderIntent.next,
      TapAction.previous => ReaderIntent.previous,
    };
  }

  return swipeIntent(trace.delta, isVertical: isVertical, slop: rules.tapSlop);
}

/// 指の動き [delta] を、動いた向きのページ送りに置き換える。
///
/// 本文は指に付いて動くので、縦書き（右から左へ読み進める）は指を右へ動かすと
/// 次へ、横書き（上から下へ読み進める）は指を上へ動かすと次へ進む。
/// 本文の進む軸に沿った動きが [slop] 以下のとき、または直交する向き
/// （Web 小説では話を切り替える向き）のほうが大きいときは何もしない。
ReaderIntent swipeIntent(
  Offset delta, {
  required bool isVertical,
  required double slop,
}) {
  // 本文の進む軸に沿った動き（正なら次へ）と、直交する動き
  final along = isVertical ? delta.dx : -delta.dy;
  final across = isVertical ? delta.dy : delta.dx;
  if (along.abs() <= slop || along.abs() < across.abs()) {
    return ReaderIntent.none;
  }
  return along > 0 ? ReaderIntent.next : ReaderIntent.previous;
}
