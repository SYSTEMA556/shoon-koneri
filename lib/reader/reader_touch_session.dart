/// 読書画面の指の受け口の状態と、その変わり方の規則（フォークで追加）。
///
/// 端末の機能にも画面の部品にも触らない純粋な Dart で、テストで振る舞いを
/// 固定している。受け口（`reader_touch_surface.dart`）は、起きたことを
/// 出来事（[TouchEvent]）にしてここへ渡し、返ってきた頼みごと（[TouchEffect]）を
/// 実行するだけ。状態を書き換えるのは [reduceTouch] だけ。
library;

import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show immutable;
import 'package:novelty/reader/reader_touch.dart';

/// 追っている指1本の様子。
@immutable
class TrackedTouch {
  /// コンストラクタ。
  const TrackedTouch({
    required this.pointer,
    required this.down,
    required this.downGlobal,
    required this.downTime,
    required this.last,
    required this.lastTime,
    this.travel = 0,
    this.hasWon = false,
    this.isLifted = false,
    this.contentWasMoving = false,
  });

  /// 指の番号。
  final int pointer;

  /// 触れた場所（受け口の左上からの位置）。
  final Offset down;

  /// 触れた場所（画面全体での位置。動いた距離を測るのに使う）。
  final Offset downGlobal;

  /// 触れた時刻。
  final Duration downTime;

  /// 最後に分かっている場所（離れたあとは、離した場所）。
  final Offset last;

  /// [last] の時刻。
  final Duration lastTime;

  /// 触れた場所から最も離れたときの距離。
  final double travel;

  /// ほかの部品が受け取らず、こちらのものに決まったか。
  final bool hasWon;

  /// 指が離れたか。
  final bool isLifted;

  /// 触れたとき、本文が指で流した勢いで動いていたか。
  final bool contentWasMoving;

  /// 触れてから離れるまでの記録。
  TouchTrace get trace => TouchTrace(
    down: down,
    up: last,
    travel: travel,
    held: lastTime - downTime,
    contentWasMoving: contentWasMoving,
  );

  TrackedTouch _copyWith({
    Offset? last,
    Duration? lastTime,
    double? travel,
    bool? hasWon,
    bool? isLifted,
  }) => TrackedTouch(
    pointer: pointer,
    down: down,
    downGlobal: downGlobal,
    downTime: downTime,
    last: last ?? this.last,
    lastTime: lastTime ?? this.lastTime,
    travel: travel ?? this.travel,
    hasWon: hasWon ?? this.hasWon,
    isLifted: isLifted ?? this.isLifted,
    contentWasMoving: contentWasMoving,
  );

  // 画面全体での位置 [global] まで動いた（最も離れた距離だけを覚える）
  TrackedTouch _reaching(Offset global) {
    final distance = (global - downGlobal).distance;
    return distance > travel ? _copyWith(travel: distance) : this;
  }
}

/// 指の受け口の状態。
@immutable
class TouchSession {
  /// コンストラクタ。
  const TouchSession({
    this.touch,
    this.scrolling = const {},
    this.justStopped = false,
  });

  /// 追っている指（追っていなければ null）。
  final TrackedTouch? touch;

  /// 指で流されて動いている最中のスクロール（部品ごとの目印）。
  final Set<Object> scrolling;

  /// 指で流した動きが、今の処理の中で止まったか。
  ///
  /// 触れて止めたときは、止まった知らせのほうが「触れた」より先に届く。
  /// 同じ処理の中で届く「触れた」に伝わるよう、処理が終わるまで覚えておく。
  final bool justStopped;

  /// 本文が、指で流した勢いで動いている（または今止まったばかり）か。
  bool get isContentMoving => scrolling.isNotEmpty || justStopped;

  TouchSession _withTouch(TrackedTouch? touch) => TouchSession(
    touch: touch,
    scrolling: scrolling,
    justStopped: justStopped,
  );

  TouchSession _withScrolling(Set<Object> scrolling, {bool? justStopped}) =>
      TouchSession(
        touch: touch,
        scrolling: Set.unmodifiable(scrolling),
        justStopped: justStopped ?? this.justStopped,
      );
}

/// 受け口に起きる出来事。
@immutable
sealed class TouchEvent {
  const TouchEvent();
}

/// 指が触れた（まだ誰が受け取るかは決まっていない）。
final class TouchPressed extends TouchEvent {
  /// コンストラクタ。
  const TouchPressed({
    required this.pointer,
    required this.position,
    required this.globalPosition,
    required this.time,
  });

  /// 指の番号。
  final int pointer;

  /// 触れた場所（受け口の左上からの位置）。
  final Offset position;

  /// 触れた場所（画面全体での位置）。
  final Offset globalPosition;

  /// 触れた時刻。
  final Duration time;
}

/// 指が動いた。
final class TouchMoved extends TouchEvent {
  /// コンストラクタ。
  const TouchMoved({required this.pointer, required this.globalPosition});

  /// 指の番号。
  final int pointer;

  /// 今の場所（画面全体での位置）。
  final Offset globalPosition;
}

/// 指が離れた。
final class TouchLifted extends TouchEvent {
  /// コンストラクタ。
  const TouchLifted({
    required this.pointer,
    required this.position,
    required this.globalPosition,
    required this.time,
  });

  /// 指の番号。
  final int pointer;

  /// 離した場所（受け口の左上からの位置）。
  final Offset position;

  /// 離した場所（画面全体での位置）。
  final Offset globalPosition;

  /// 離した時刻。
  final Duration time;
}

/// 指が取り消された（システムに奪われた、2本目の指が触れた）。
final class TouchInterrupted extends TouchEvent {
  /// コンストラクタ。[pointer] を省くと、追っている指がどれでも取り消す。
  const TouchInterrupted({this.pointer});

  /// 取り消された指の番号（どの指でもよければ null）。
  final int? pointer;
}

/// ほかの部品が受け取らず、指がこちらのものに決まった。
final class ArenaWon extends TouchEvent {
  /// コンストラクタ。
  const ArenaWon(this.pointer);

  /// 指の番号。
  final int pointer;
}

/// ほかの部品（スクロールやボタン）が指を受け取った。
final class ArenaLost extends TouchEvent {
  /// コンストラクタ。
  const ArenaLost(this.pointer);

  /// 指の番号。
  final int pointer;
}

/// 中のスクロールが動き始めた。
final class ScrollBegan extends TouchEvent {
  /// コンストラクタ。
  const ScrollBegan(this.source, {required this.byUser});

  /// 動き始めた部品の目印。
  final Object source;

  /// 指で動かし始めたか（ページ送りなど自分で動かしたものは false）。
  final bool byUser;
}

/// 中のスクロールが止まった。
final class ScrollStopped extends TouchEvent {
  /// コンストラクタ。
  const ScrollStopped(this.source);

  /// 止まった部品の目印。
  final Object source;
}

/// 動いている途中のスクロールが、画面から外れた（止まった知らせは来ない）。
final class ScrollSourcesGone extends TouchEvent {
  /// コンストラクタ。
  const ScrollSourcesGone(this.sources);

  /// 外れた部品の目印。
  final Set<Object> sources;
}

/// 今の処理（1つの入力の配り終わり）が済んだ。
final class DispatchSettled extends TouchEvent {
  /// コンストラクタ。
  const DispatchSettled();
}

/// 長押しとみなす時間がたった。
final class LongPressElapsed extends TouchEvent {
  /// コンストラクタ。
  const LongPressElapsed();
}

/// 受け口が、状態の外に対して頼むこと。
@immutable
sealed class TouchEffect {
  const TouchEffect();
}

/// 指の続きを受け取るのをやめる。
final class StopTracking extends TouchEffect {
  /// コンストラクタ。
  const StopTracking(this.pointer);

  /// 指の番号。
  final int pointer;

  @override
  bool operator ==(Object other) =>
      other is StopTracking && other.pointer == pointer;

  @override
  int get hashCode => Object.hash(StopTracking, pointer);

  @override
  String toString() => 'StopTracking($pointer)';
}

/// 指の取り合いへの登録を片付ける。
final class ResolveArena extends TouchEffect {
  /// コンストラクタ。
  const ResolveArena(this.pointer, {required this.accepted});

  /// 指の番号。
  final int pointer;

  /// こちらが受け取ったか（譲ったなら false）。
  final bool accepted;

  @override
  bool operator ==(Object other) =>
      other is ResolveArena &&
      other.pointer == pointer &&
      other.accepted == accepted;

  @override
  int get hashCode => Object.hash(ResolveArena, pointer, accepted);

  @override
  String toString() => 'ResolveArena($pointer, accepted: $accepted)';
}

/// 長押しの合図までの待ちを始める（[after] たったら [LongPressElapsed]）。
final class ArmLongPress extends TouchEffect {
  /// コンストラクタ。
  const ArmLongPress(this.after);

  /// 待つ時間。
  final Duration after;

  @override
  bool operator ==(Object other) =>
      other is ArmLongPress && other.after == after;

  @override
  int get hashCode => Object.hash(ArmLongPress, after);

  @override
  String toString() => 'ArmLongPress($after)';
}

/// 長押しの合図までの待ちをやめる。
final class DisarmLongPress extends TouchEffect {
  /// コンストラクタ。
  const DisarmLongPress();
}

/// 長押しになった（このまま離せばしおりになる）ことを知らせる。
final class SignalLongPress extends TouchEffect {
  /// コンストラクタ。
  const SignalLongPress();
}

/// 誰にも受け取られなかった指の記録を渡す（何の操作かは、このあと決める）。
final class ReportTouch extends TouchEffect {
  /// コンストラクタ。
  const ReportTouch(this.trace);

  /// 触れてから離れるまでの記録。
  final TouchTrace trace;
}

/// 今の処理が済んだら、[DispatchSettled] を伝える。
final class SettleAfterDispatch extends TouchEffect {
  /// コンストラクタ。
  const SettleAfterDispatch();
}

/// 出来事のあとの状態と、頼みごと（順に実行する）。
typedef TouchStep = ({TouchSession session, List<TouchEffect> effects});

/// [session] に [event] が起きたあとの状態と、頼みごとを返す。
///
/// [rules] はタップ・長押しの境目、[canPin] は長押しでしおりを挟めるか。
/// 状態の書き換えは、すべてここを通す。関係のない出来事では、[session] を
/// そのまま返す。
TouchStep reduceTouch(
  TouchSession session,
  TouchEvent event, {
  required ReaderTouchRules rules,
  required bool canPin,
}) {
  final touch = session.touch;
  TouchStep unchanged() => (session: session, effects: const []);

  switch (event) {
    case TouchPressed():
      // 指は1本だけ追う
      if (touch != null) return unchanged();
      final moving = session.isContentMoving;
      return (
        session: session._withTouch(
          TrackedTouch(
            pointer: event.pointer,
            down: event.position,
            downGlobal: event.globalPosition,
            downTime: event.time,
            last: event.position,
            lastTime: event.time,
            contentWasMoving: moving,
          ),
        ),
        // 動いている本文を止めるためのタッチは、長押しにしない
        effects: [if (canPin && !moving) ArmLongPress(rules.longPress)],
      );

    case TouchMoved(:final pointer, :final globalPosition):
      if (touch == null || touch.pointer != pointer) return unchanged();
      return (
        session: session._withTouch(touch._reaching(globalPosition)),
        effects: const [],
      );

    case TouchLifted(:final pointer):
      if (touch == null || touch.pointer != pointer) return unchanged();
      final lifted = touch
          ._reaching(event.globalPosition)
          ._copyWith(
            last: event.position,
            lastTime: event.time,
            isLifted: true,
          );
      // まだ勝敗が付いていなければ、このあと取り合いが決める
      if (!lifted.hasWon) {
        return (
          session: session._withTouch(lifted),
          effects: [StopTracking(pointer)],
        );
      }
      return _finished(session, lifted, before: [StopTracking(pointer)]);

    case ArenaWon(:final pointer):
      if (touch == null || touch.pointer != pointer) return unchanged();
      final won = touch._copyWith(hasWon: true);
      if (!won.isLifted) {
        return (session: session._withTouch(won), effects: const []);
      }
      return _finished(session, won);

    case ArenaLost(:final pointer):
      if (touch == null || touch.pointer != pointer) return unchanged();
      return _cancelled(session, touch);

    case TouchInterrupted(:final pointer):
      if (touch == null) return unchanged();
      if (pointer != null && pointer != touch.pointer) return unchanged();
      return _cancelled(session, touch);

    case ScrollBegan(:final source, :final byUser):
      // 指で動かし始めたものだけを数える（ページ送りなど自分の動きは数えない）
      if (!byUser || session.scrolling.contains(source)) return unchanged();
      return (
        session: session._withScrolling({...session.scrolling, source}),
        effects: const [],
      );

    case ScrollStopped(:final source):
      if (!session.scrolling.contains(source)) return unchanged();
      return (
        session: session._withScrolling(
          session.scrolling.difference({source}),
          justStopped: true,
        ),
        effects: const [SettleAfterDispatch()],
      );

    case ScrollSourcesGone(:final sources):
      final remaining = session.scrolling.difference(sources);
      if (remaining.length == session.scrolling.length) return unchanged();
      return (session: session._withScrolling(remaining), effects: const []);

    case DispatchSettled():
      if (!session.justStopped) return unchanged();
      return (
        session: session._withScrolling(session.scrolling, justStopped: false),
        effects: const [],
      );

    case LongPressElapsed():
      if (touch == null || touch.isLifted) return unchanged();
      final isLongPress = rules.isLongPress(
        travel: touch.travel,
        held: rules.longPress,
      );
      return (
        session: session,
        effects: [if (isLongPress) const SignalLongPress()],
      );
  }
}

// 誰にも受け取られないまま指が離れた: 片付けて、記録を渡す
TouchStep _finished(
  TouchSession session,
  TrackedTouch touch, {
  List<TouchEffect> before = const [],
}) => (
  session: session._withTouch(null),
  effects: [
    ...before,
    // 勝負は付いているので、取り合いへの登録の後始末だけになる
    ResolveArena(touch.pointer, accepted: true),
    const DisarmLongPress(),
    ReportTouch(touch.trace),
  ],
);

// ほかの部品が受け取った、または取り消された: 記録は渡さずに片付ける
TouchStep _cancelled(TouchSession session, TrackedTouch touch) => (
  session: session._withTouch(null),
  effects: [
    if (!touch.isLifted) StopTracking(touch.pointer),
    ResolveArena(touch.pointer, accepted: false),
    const DisarmLongPress(),
  ],
);
