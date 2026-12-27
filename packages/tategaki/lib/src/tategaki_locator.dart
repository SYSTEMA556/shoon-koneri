import 'dart:ui' show Offset;

/// 画面全体での場所 [globalPosition] に描かれている要素の位置を返す関数。
typedef TategakiElementLookup = int? Function(Offset globalPosition);

/// 画面の上の場所から、そこに描かれている要素を求める窓口
///
/// `TategakiText`・`TategakiTextPaged` の `locator` に渡すと、表示している
/// 間だけ答える（本文をたたいて、その文へ読み上げを移すときなどに使う）。
class TategakiLocator {
  TategakiElementLookup? _lookup;

  /// 表示している部品につながっているか
  bool get isAttached => _lookup != null;

  /// 画面全体での場所 [globalPosition] に描かれている要素の位置
  /// （要素リストでの番号）
  ///
  /// 列の上下の外は、その列の端の文字として扱う。列の無い所、空の列、
  /// 表示していないときは null。
  int? elementAt(Offset globalPosition) => _lookup?.call(globalPosition);

  /// 求め方をつなぐ（表示する部品の内部で使う）
  // ignore: use_setters_to_change_properties
  void attach(TategakiElementLookup lookup) {
    _lookup = lookup;
  }

  /// 求め方を外す（表示する部品の内部で使う）
  ///
  /// 部品を取り替えたとき、新しい部品がつないだあとに古い部品の後始末が
  /// 来ることがあるので、[lookup] が今つながっているときだけ外す。
  void detach(TategakiElementLookup lookup) {
    if (_lookup == lookup) _lookup = null;
  }
}
