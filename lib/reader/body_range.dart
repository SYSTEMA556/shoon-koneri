import 'dart:ui';

import 'package:flutter/foundation.dart';

/// 本文位置の範囲（[start] から、[end] の手前まで）。
///
/// 本文位置は、読み上げ（`SpeechDocument`）と同じ数え方で数える（地の文は
/// 文字数、ルビ・傍点は親文字の文字数、改行は 1）。縦書きの要素の番号の範囲
/// （`({int start, int end})`）とは別の型にして、取り違えないようにする。
@immutable
class BodyRange {
  /// コンストラクタ。
  const BodyRange(this.start, this.end);

  /// 始め（本文位置、含む）。
  final int start;

  /// 終わり（本文位置、含まない）。
  final int end;

  /// 1文字も含まないか。
  bool get isEmpty => start >= end;

  /// 本文位置 [offset] を含むか。
  bool contains(int offset) => offset >= start && offset < end;

  /// 本文位置の範囲 [from]〜[to]（[to] は含まない）と、1文字でも重なるか。
  bool overlaps(int from, int to) => from < end && to > start;

  @override
  bool operator ==(Object other) =>
      other is BodyRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'BodyRange($start-$end)';
}

/// 色を付ける範囲と、その色（読み上げ中の文など）。
///
/// 範囲と色を1つの値にして、「範囲はあるのに色が無い」といった半端な形を
/// 作れないようにする（縦書きの `TategakiHighlight` と同じ形）。
@immutable
class BodyHighlight {
  /// コンストラクタ。
  const BodyHighlight(this.range, this.color);

  /// 色を付ける範囲。
  final BodyRange range;

  /// 背景色。
  final Color color;

  @override
  bool operator ==(Object other) =>
      other is BodyHighlight && other.range == range && other.color == color;

  @override
  int get hashCode => Object.hash(range, color);

  @override
  String toString() => 'BodyHighlight($range, $color)';
}
