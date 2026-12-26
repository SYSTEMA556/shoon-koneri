/// 読書画面のページ移動で、どこへ動くかを決める規則（フォークで追加）。
///
/// 端末の機能にも画面の部品にも触らない純粋な Dart で、テストで振る舞いを
/// 固定している。実際に動かすのは `reader_navigation.dart` で、ここでは
/// 「どこへ動くか」と「向かっている先をいつまで覚えておくか」だけを決める。
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

/// スクロールの表示で1回に送る量（画面に対する割合）。
///
/// 前の画面の終わりが少し残るようにして、どこまで読んだかを見失わなくする。
const double scrollStepRatio = 0.9;

/// ページ送りの表示で、[from] から [direction]（1: 次、-1: 前）へ
/// 1ページ動くときの行き先。端にいて動けなければ null。
///
/// [pageCount] が 0（まだページに分けていない）なら、先へは進める。
int? pageTarget({
  required int from,
  required int direction,
  required int pageCount,
}) {
  final target = from + direction;
  if (target < 0 || (pageCount > 0 && target >= pageCount)) return null;
  return target;
}

/// ページ送りの表示で、どのページから数えて動くか。
///
/// ふつうは今のページ（[page] に最も近いページ）。
/// 自分で始めた移動（[heading]）がまだ続いているか、その途中で止められて
/// ページの間にいるときは、向かっていた先から数える。続けて押した回数ぶん
/// 進むようにするため。
int pageOrigin({required double page, PageHeading? heading}) {
  if (heading == null) return page.round();
  final low = math.min(heading.from, heading.to);
  final high = math.max(heading.from, heading.to);
  // 別の所へ移っていたら、向かっていた先は関係ない
  if (page < low || page > high) return page.round();
  final isBetween = page > low && page < high;
  return heading.isAnimating || isBetween ? heading.to : page.round();
}

/// スクロールの表示で、画面1枚ぶん（の 9 割）送るときの行き先。
///
/// 端を越えない。すでに端にいて動けなければ null。
double? scrollTarget({
  required double pixels,
  required double viewport,
  required double min,
  required double max,
  required int direction,
}) {
  final target = (pixels + viewport * scrollStepRatio * direction).clamp(
    min,
    max,
  );
  return (target - pixels).abs() < 1 ? null : target;
}

/// ページ送りの表示で、自分で始めた移動の出発点と行き先。
///
/// 出発点と行き先は必ずそろい、動いているかどうかもこの中に持つ
/// （行き先が無いのに動いている、という組み合わせは作れない）。
@immutable
class PageHeading {
  /// コンストラクタ。
  const PageHeading({
    required this.from,
    required this.to,
    this.isAnimating = false,
  });

  /// 移動を始めたとき、すぐ手前にあったページ。
  final int from;

  /// 向かっている先のページ。
  final int to;

  /// 移動がまだ続いているか（false なら、途中で止められたまま）。
  final bool isAnimating;

  // 移動が止まったあと（出発点と行き先は覚えたまま）
  PageHeading _stopped() => PageHeading(from: from, to: to);

  @override
  bool operator ==(Object other) =>
      other is PageHeading &&
      other.from == from &&
      other.to == to &&
      other.isAnimating == isAnimating;

  @override
  int get hashCode => Object.hash(from, to, isAnimating);

  @override
  String toString() =>
      'PageHeading(from: $from, to: $to, isAnimating: $isAnimating)';
}

/// ページ送りの表示で、自分で始めた移動の覚え書き。
///
/// 書き換えるのは [reducePageTurn] だけ。
@immutable
class PageTurnState {
  /// コンストラクタ。
  const PageTurnState({this.serial = 0, this.heading});

  /// これまでに始めた移動の数（移動の終わりの知らせを見分ける番号になる）。
  final int serial;

  /// 向かっている先（覚えていなければ null）。
  ///
  /// 移動の途中か、途中で止められてページの間にいる間だけ覚えておく。
  final PageHeading? heading;

  /// 自分で始めた移動が、まだ続いているか。
  bool get isAnimating => heading?.isAnimating ?? false;

  // 移動が止まったあと（行き先は覚えたまま）
  PageTurnState _stopped() =>
      PageTurnState(serial: serial, heading: heading?._stopped());

  // ページの上にきちんと止まっていたら、向かっていた先を忘れる
  PageTurnState _settledAt(double page) =>
      (page - page.roundToDouble()).abs() < 1e-6
      ? PageTurnState(serial: serial)
      : this;

  @override
  bool operator ==(Object other) =>
      other is PageTurnState &&
      other.serial == serial &&
      other.heading == heading;

  @override
  int get hashCode => Object.hash(serial, heading);

  @override
  String toString() => 'PageTurnState(serial: $serial, heading: $heading)';
}

/// ページ送りの覚え書きに起きる出来事。
@immutable
sealed class PageTurnEvent {
  const PageTurnEvent();
}

/// 1ページ送るよう頼まれた。
final class PageTurnRequested extends PageTurnEvent {
  /// コンストラクタ。
  const PageTurnRequested({
    required this.direction,
    required this.page,
    required this.pageCount,
  });

  /// 送る向き（1: 次、-1: 前）。
  final int direction;

  /// 今の位置（ページの間にいれば小数）。
  final double page;

  /// 総ページ数（まだ分けていなければ 0）。
  final int pageCount;
}

/// ページの位置が変わった（指で動かした、別のページへ飛んだ、など）。
final class PageMoved extends PageTurnEvent {
  /// コンストラクタ。
  const PageMoved(this.page);

  /// 今の位置。
  final double page;
}

/// 始めた移動が終わった（行き先に着いた、または途中で止められた）。
final class PageTurnEnded extends PageTurnEvent {
  /// コンストラクタ。
  const PageTurnEnded({required this.serial, required this.page});

  /// 終わった移動の番号（始めたときの [PageTurnState.serial]）。
  final int serial;

  /// 終わったときの位置。
  final double page;
}

/// 出来事のあとの覚え書きと、始める移動の行き先（始めなければ null）。
typedef PageTurnStep = ({PageTurnState state, int? animateTo});

/// [state] に [event] が起きたあとの覚え書きと、始める移動を返す。
///
/// 覚え書きの書き換えは、すべてここを通す。
PageTurnStep reducePageTurn(PageTurnState state, PageTurnEvent event) {
  switch (event) {
    case PageTurnRequested(:final direction, :final page, :final pageCount):
      final target = pageTarget(
        from: pageOrigin(page: page, heading: state.heading),
        direction: direction,
        pageCount: pageCount,
      );
      if (target == null) return (state: state, animateTo: null);
      return (
        state: PageTurnState(
          serial: state.serial + 1,
          heading: PageHeading(
            // 出発点は、今いる所のすぐ手前のページ
            from: target > page ? page.floor() : page.ceil(),
            to: target,
            isAnimating: true,
          ),
        ),
        animateTo: target,
      );
    case PageMoved(:final page):
      return (
        state: state.isAnimating ? state : state._settledAt(page),
        animateTo: null,
      );
    case PageTurnEnded(:final serial, :final page):
      // 次の移動が始まっていたら、そちらに任せる
      if (serial != state.serial) return (state: state, animateTo: null);
      return (state: state._stopped()._settledAt(page), animateTo: null);
  }
}
