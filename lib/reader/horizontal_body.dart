/// 横書きの本文の並べ方（部品を知らない計算）。
///
/// 本文の要素を「並べるもの」の列に直し、並べた文字の中での位置と本文位置の
/// 対応を引けるようにする。画面に並べる部品（`NovelContentView`）は、並べるもの
/// 1つを部品1つに直すだけなので、並びと対応がずれない。
library;

import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/body_range.dart';

/// 横書きで並べるもの、ひとつ。
@immutable
sealed class BodyPiece {
  const BodyPiece(this.start);

  /// 先頭の文字の本文位置。
  final int start;

  /// 並べた文字の中で占める長さ（地の文は文字数、ほかは 1）。
  int get shownLength;
}

/// そのまま並べる文字（1文字が、本文の1文字）。
final class BodyText extends BodyPiece {
  /// コンストラクタ。
  const BodyText(super.start, this.text, {this.highlighted = false});

  /// 並べる文字。
  final String text;

  /// 色を付けるか。
  final bool highlighted;

  @override
  int get shownLength => text.length;
}

/// ルビを振った文字（1つの埋め込みで、親文字の何文字かを表す）。
final class BodyRuby extends BodyPiece {
  /// コンストラクタ。
  const BodyRuby(
    super.start,
    this.base,
    this.ruby, {
    this.highlighted = false,
  });

  /// 親文字。
  final String base;

  /// 読み。
  final String ruby;

  /// 色を付けるか。
  final bool highlighted;

  @override
  int get shownLength => 1;
}

/// 傍点を打った文字（1つの埋め込みで、親文字の何文字かを表す）。
final class BodyKenten extends BodyPiece {
  /// コンストラクタ。
  const BodyKenten(
    super.start,
    this.base,
    this.mark, {
    this.highlighted = false,
  });

  /// 親文字。
  final String base;

  /// 傍点の字。
  final String mark;

  /// 色を付けるか。
  final bool highlighted;

  @override
  int get shownLength => 1;
}

/// 改行。
final class BodyLineBreak extends BodyPiece {
  /// コンストラクタ。
  const BodyLineBreak(super.start);

  @override
  int get shownLength => 1;
}

/// 色を付ける範囲の先頭に置く目印（自動スクロールの基準。大きさは無い）。
///
/// [start] は、範囲の頭の本文位置。
final class BodyAnchor extends BodyPiece {
  /// コンストラクタ。
  const BodyAnchor(super.start);

  @override
  int get shownLength => 1;
}

/// 本文 [elements] を、横書きで並べるものの列に直す。
///
/// [highlight] を渡すと、その範囲にかかるものに色を付ける印を付ける。地の文は
/// 範囲の前・中・後に切り、ルビ・傍点は丸ごと色を付ける（途中では切らない）。
/// [anchored] なら、範囲の頭に目印を置く。空の範囲は、範囲なしと同じ。
List<BodyPiece> layoutHorizontalBody(
  List<NovelContentElement> elements, {
  required bool isRubyEnabled,
  BodyRange? highlight,
  bool anchored = true,
}) {
  final range = highlight == null || highlight.isEmpty ? null : highlight;
  final pieces = <BodyPiece>[];
  var offset = 0;
  for (final element in elements) {
    final end = offset + _bodyLengthOf(element);
    final highlighted = range != null && range.overlaps(offset, end);
    pieces.addAll([
      // 地の文は、切った中の頭に目印を置く（_splitText）
      if (anchored && element is! PlainText && _startsIn(range, offset, end))
        BodyAnchor(range!.start),
      ...switch (element) {
        PlainText(:final text) when range != null && highlighted => _splitText(
          text,
          offset,
          range,
          anchored: anchored,
        ),
        PlainText(:final text) => _text(offset, text),
        RubyText(:final base, :final ruby) when isRubyEnabled => [
          BodyRuby(offset, base, ruby, highlighted: highlighted),
        ],
        // ルビを消しているときは、親文字だけを地の文として並べる
        RubyText(:final base) => _text(offset, base, highlighted: highlighted),
        Kenten(:final base, :final mark) => [
          BodyKenten(offset, base, mark, highlighted: highlighted),
        ],
        NewLine() => [BodyLineBreak(offset)],
      },
    ]);
    offset = end;
  }
  return pieces;
}

// 本文位置の数え方（地の文は文字数、ルビ・傍点は親文字の文字数、改行は 1）
int _bodyLengthOf(NovelContentElement element) => switch (element) {
  PlainText(:final text) => text.length,
  RubyText(:final base) => base.length,
  Kenten(:final base) => base.length,
  NewLine() => 1,
};

// 範囲が、本文位置 [from]〜[to] の中から始まるか
bool _startsIn(BodyRange? range, int from, int to) =>
    range != null && range.start >= from && range.start < to;

// 中身があれば、地の文として1つ並べる
List<BodyPiece> _text(int start, String text, {bool highlighted = false}) => [
  if (text.isNotEmpty) BodyText(start, text, highlighted: highlighted),
];

// 範囲にかかる地の文を、範囲の前・中・後に切る（[start] は先頭の本文位置）
List<BodyPiece> _splitText(
  String text,
  int start,
  BodyRange range, {
  required bool anchored,
}) {
  final from = (range.start - start).clamp(0, text.length);
  final to = (range.end - start).clamp(0, text.length);
  return [
    ..._text(start, text.substring(0, from)),
    if (anchored && _startsIn(range, start, start + text.length))
      BodyAnchor(range.start),
    ..._text(start + from, text.substring(from, to), highlighted: true),
    ..._text(start + to, text.substring(to)),
  ];
}

/// 横書きで並べた文字の中での位置と、本文位置の対応。
///
/// 画面に並べる文字は、本文と数え方が違う。ルビ・傍点は1つの埋め込み
/// （1文字ぶん）で親文字の何文字かを表し、読み上げ中は色を付ける範囲の先頭に
/// 目印の埋め込みが1つ入る。たたいた場所の文字を本文位置に直すのに使う。
@immutable
class SpanOffsets {
  const SpanOffsets._(this._pieces, this._starts, this.length);

  /// 並べるものの列 [pieces] から、対応を作る。
  factory SpanOffsets.of(List<BodyPiece> pieces) {
    final starts = <int>[];
    var shown = 0;
    for (final piece in pieces) {
      starts.add(shown);
      shown += piece.shownLength;
    }
    return SpanOffsets._(pieces, starts, shown);
  }

  // 並べるもの（並べた順）
  final List<BodyPiece> _pieces;

  // それぞれの、並べた文字の中での先頭の位置
  final List<int> _starts;

  /// 並べた文字の総数（埋め込みは1文字と数える）。
  final int length;

  /// 並べた文字の中での位置 [index] にある文字の、本文位置。
  ///
  /// 改行の位置（行の終わりより先をたたいたとき）は、その行の最後の文字。
  /// 空の行と、範囲の外は null。
  int? bodyOffsetAt(int index) {
    final at = _pieceAt(index);
    if (at == null) return null;
    if (_pieces[at] is! BodyLineBreak) return _bodyOffsetIn(at, index);
    final before = _pieceAt(index - 1);
    if (before == null || _pieces[before] is BodyLineBreak) return null;
    return _bodyOffsetIn(before, index - 1);
  }

  /// 文字と文字の間の位置 [caret] が指す文字の、本文位置。
  ///
  /// 文字を並べる仕組みは、たたいた場所を「文字と文字の間」で答える。文字の
  /// 右半分をたたくと「次の位置・手前寄り」が返るので、手前の文字に直す。
  /// 端を越える位置は端の文字に収める。何も並べていなければ null。
  int? bodyOffsetAtCaret(TextPosition caret) {
    if (length == 0) return null;
    final index = caret.affinity == TextAffinity.upstream
        ? caret.offset - 1
        : caret.offset;
    return bodyOffsetAt(index.clamp(0, length - 1));
  }

  // [at] 番目のものの中の位置 [index] の、本文位置
  int _bodyOffsetIn(int at, int index) => switch (_pieces[at]) {
    // 地の文は、1文字が本文の1文字
    BodyText(:final start) => start + (index - _starts[at]),
    // 埋め込みは、どこをたたいても先頭
    BodyPiece(:final start) => start,
  };

  // 位置 [index] を含むものの番号（範囲の外なら null）
  int? _pieceAt(int index) {
    if (index < 0 || index >= length) return null;
    // 先頭の位置が index 以下の、最後のものを二分探索で探す
    var low = 0;
    var high = _starts.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_starts[mid] <= index) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }
}
