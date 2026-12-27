/// 画面の上の場所から、そこにある文字の本文位置を求める窓口（フォークで追加）。
library;

import 'dart:ui' show Offset, VoidCallback;

/// 画面全体での場所 [globalPosition] にある文字の、本文位置を返す関数。
///
/// 文字の無い所（本文の外、空の行）なら null。
typedef BodyOffsetLookup = int? Function(Offset globalPosition);

/// 画面の上の場所から、そこにある文字の本文位置を求める窓口。
///
/// 求め方は表示の形（横書き・縦書きのスクロール・縦書きのページ送り）ごとに
/// 違うので、本文を描く部品が自分の求め方を登録し（[attach]）、読書画面は
/// 場所を渡して尋ねるだけにする（[bodyOffsetAt]）。
///
/// 本文位置は、読み上げ（`SpeechDocument`）と同じ数え方（地の文は文字数、
/// ルビ・傍点は親文字の文字数、改行は1）。
class ReaderTextLocator {
  BodyOffsetLookup? _lookup;

  /// 本文を描く部品が、求め方を登録しているか。
  bool get isAttached => _lookup != null;

  /// 画面全体での場所 [globalPosition] にある文字の、本文位置。
  ///
  /// 文字の無い所と、本文が画面に出ていないときは null。
  int? bodyOffsetAt(Offset globalPosition) => _lookup?.call(globalPosition);

  /// 求め方を登録し、外すための関数を返す。
  ///
  /// 表示の形を切り替えると、新しい部品の登録のあとに古い部品の後始末が
  /// 来ることがある。返した関数は、自分の登録が残っているときだけ外す。
  VoidCallback attach(BodyOffsetLookup lookup) {
    _lookup = lookup;
    return () {
      if (identical(_lookup, lookup)) _lookup = null;
    };
  }
}
