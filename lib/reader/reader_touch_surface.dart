/// 読書画面の指の受け口（フォークで追加）。
///
/// 本文の上の指の動きをここ1か所で受ける。ここにあるのは、起きたことを
/// 出来事にして `reader_touch_session.dart` の純粋な規則へ渡すことと、
/// 返ってきた頼みごと（振動・待ち・指の取り合いの後始末・操作の通知）を
/// 実行することだけ。状態の持ち方も、何の操作かも、ここでは決めない。
library;

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:novelty/reader/reader_appearance.dart';
import 'package:novelty/reader/reader_touch.dart';
import 'package:novelty/reader/reader_touch_session.dart';
import 'package:novelty/reader/tap_zone_guide.dart';

/// 指1本の動きと、指の取り合いの勝ち負けを、出来事（[TouchEvent]）にして
/// 渡すだけの認識器。
///
/// 標準のタップの認識と違い、指が動いても自分からは降りない。自分から勝ちを
/// 取りに行くこともないので、ほかの部品（スクロールやボタン）の動きは変えない。
/// どうするかは受け取る側が決め、[stopTracking] と [settle] で頼んでくる。
class TouchEventRecognizer extends OneSequenceGestureRecognizer {
  /// コンストラクタ。マウスは主ボタン（左）だけを見る。
  TouchEventRecognizer({required this.isIdle, super.debugOwner})
    : super(allowedButtonsFilter: (buttons) => buttons == kPrimaryButton);

  /// 指を追っていないか（追っている間は、2本目の指を受け付けない）。
  final bool Function() isIdle;

  /// 起きたことを渡す先（後始末のときは null にする）。
  ValueChanged<TouchEvent>? onEvent;

  @override
  String get debugDescription => 'reader touch';

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      isIdle() && super.isPointerAllowed(event);

  @override
  void handleNonAllowedPointer(PointerDownEvent event) {
    super.handleNonAllowedPointer(event);
    // すでに勝っていると、取り合いからは取り消しが来ないので、こちらから伝える
    _emit(const ExtraTouchPressed());
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _emit(
      TouchPressed(
        pointer: event.pointer,
        position: event.localPosition,
        globalPosition: event.position,
        time: event.timeStamp,
      ),
    );
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _emit(
        TouchMoved(pointer: event.pointer, globalPosition: event.position),
      );
    } else if (event is PointerUpEvent) {
      _emit(
        TouchLifted(
          pointer: event.pointer,
          position: event.localPosition,
          globalPosition: event.position,
          time: event.timeStamp,
        ),
      );
    } else if (event is PointerCancelEvent) {
      _emit(TouchInterrupted(pointer: event.pointer));
    }
  }

  @override
  void acceptGesture(int pointer) => _emit(ArenaWon(pointer));

  @override
  void rejectGesture(int pointer) => _emit(ArenaLost(pointer));

  @override
  void didStopTrackingLastPointer(int pointer) {}

  /// 指 [pointer] の続きを受け取るのをやめる。
  void stopTracking(int pointer) => stopTrackingPointer(pointer);

  /// 指 [pointer] の取り合いへの登録を片付ける。
  void settle(int pointer, {required bool accepted}) => resolvePointer(
    pointer,
    accepted ? GestureDisposition.accepted : GestureDisposition.rejected,
  );

  void _emit(TouchEvent event) {
    final callback = onEvent;
    if (callback != null) {
      invokeCallback<void>('onEvent', () => callback(event));
    }
  }
}

/// 読書画面の本文の上に置く、指の受け口。
///
/// タップ・長押し・ページ送りの動きを [ReaderIntent] にして [onIntent] へ渡す。
/// 続けて2回たたいたもの（ダブルタップ）は、[onDoubleTap] へ場所を渡す。
/// 中のスクロールやボタンが受け取った指は、ここでは何もしない。
/// ページボタンの目印（設定で濃さを 0 にすると非表示）もここで描く。
class ReaderTouchSurface extends StatefulWidget {
  /// コンストラクタ。
  const ReaderTouchSurface({
    required this.isVertical,
    required this.onIntent,
    required this.child,
    this.zones,
    this.guideOpacity = 0,
    this.canPin = true,
    this.onDoubleTap,
    super.key,
  });

  /// 縦書きか（ページボタンの向きと、動きを送る向きが変わる）。
  final bool isVertical;

  /// 長押しでしおりを挟めるか（挟めない画面では、長押しもタップとして扱う）。
  final bool canPin;

  /// ページボタンの設定（無効なら null）。
  final TapZoneConfig? zones;

  /// ページボタンの目印の濃さ（0.0〜1.0。0 なら出さない）。
  final double guideOpacity;

  /// 操作が決まったときに呼ぶ（[ReaderIntent.none] では呼ばない）。
  final ValueChanged<ReaderIntent> onIntent;

  /// 続けて2回たたかれたときに、2回目に触れた場所（画面全体での位置）を
  /// 渡して呼ぶ。そのタップは [onIntent] へは渡さない。
  ///
  /// null なら見分けない。渡している間は、2回目を待つぶん、1回のタップが
  /// [onIntent] へ渡るのが遅れる（動かす操作と長押しは遅れない）。
  final ValueChanged<Offset>? onDoubleTap;

  /// 本文。
  final Widget child;

  @override
  State<ReaderTouchSurface> createState() => _ReaderTouchSurfaceState();
}

class _ReaderTouchSurfaceState extends State<ReaderTouchSurface> {
  late final TouchEventRecognizer _recognizer = TouchEventRecognizer(
    isIdle: () => _session.touch == null,
    debugOwner: this,
  )..onEvent = _handlePointer;

  // 受け口の状態。決まりは reader_touch_session.dart にあり、
  // 書き換えるのは _dispatch だけ
  TouchSession _session = const TouchSession();

  // タップ・長押しの境目（端末の設定から決まる）
  ReaderTouchRules _rules = const ReaderTouchRules();

  // 長押しの合図までの待ち（頼まれて始め、頼まれてやめる）
  Timer? _longPressTimer;

  // 2回目のタップの待ち（頼まれて始め、頼まれてやめる）
  Timer? _doubleTapTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // スクロールの部品が指を受け取り始める距離にそろえる
    _rules = ReaderTouchRules(
      tapSlop:
          MediaQuery.maybeGestureSettingsOf(context)?.touchSlop ?? kTouchSlop,
    );
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _doubleTapTimer?.cancel();
    _recognizer
      ..onEvent = null
      ..dispose();
    super.dispose();
  }

  // 出来事を状態に伝え、頼まれたことを順に実行する
  void _dispatch(TouchEvent event) {
    if (!mounted) return;
    final step = reduceTouch(
      _session,
      event,
      rules: _rules,
      canPin: widget.canPin,
      doubleTap: widget.onDoubleTap != null,
    );
    _session = step.session;
    step.effects.forEach(_perform);
  }

  void _perform(TouchEffect effect) {
    switch (effect) {
      case StopTracking(:final pointer):
        _recognizer.stopTracking(pointer);
      case ResolveArena(:final pointer, :final accepted):
        _recognizer.settle(pointer, accepted: accepted);
      case ArmLongPress(:final after):
        _longPressTimer?.cancel();
        _longPressTimer = Timer(
          after,
          () => _dispatch(const LongPressElapsed()),
        );
      case DisarmLongPress():
        _longPressTimer?.cancel();
        _longPressTimer = null;
      case SignalLongPress():
        // このまま離せばしおりになることを、軽い振動で知らせる
        unawaited(HapticFeedback.selectionClick());
      case ReportTouch(:final trace):
        _report(trace);
      case SettleAfterDispatch():
        scheduleMicrotask(() => _dispatch(const DispatchSettled()));
      case ArmDoubleTap(:final after):
        _doubleTapTimer?.cancel();
        _doubleTapTimer = Timer(
          after,
          () => _dispatch(const DoubleTapWindowElapsed()),
        );
      case DisarmDoubleTap():
        _doubleTapTimer?.cancel();
        _doubleTapTimer = null;
      case ReportDoubleTap(:final trace):
        _reportDoubleTap(trace);
    }
  }

  // 続けて2回たたかれた場所を、画面全体での位置にして知らせる
  void _reportDoubleTap(TouchTrace trace) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    widget.onDoubleTap?.call(box.localToGlobal(trace.down));
  }

  // 誰にも受け取られなかった指の記録を、操作にして知らせる
  void _report(TouchTrace trace) {
    final size = context.size;
    if (size == null) return;
    final intent = resolveReaderTouch(
      trace,
      size: size,
      zones: widget.zones,
      isVertical: widget.isVertical,
      canPin: widget.canPin,
      rules: _rules,
    );
    if (intent != ReaderIntent.none) widget.onIntent(intent);
  }

  void _handlePointer(TouchEvent event) {
    if (event is TouchPressed) {
      // 動いている途中で画面から外れた部品は、止まった知らせが来ない
      final gone = _session.scrolling
          .whereType<BuildContext>()
          .where((source) => !source.mounted)
          .toSet();
      if (gone.isNotEmpty) _dispatch(ScrollSourcesGone(gone));
    }
    _dispatch(event);
  }

  bool _handleScroll(ScrollNotification notification) {
    final source = notification.context;
    if (source == null) return false;
    if (notification is ScrollStartNotification) {
      _dispatch(
        ScrollBegan(source, byUser: notification.dragDetails != null),
      );
    } else if (notification is ScrollEndNotification) {
      _dispatch(ScrollStopped(source));
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final zones = widget.zones;
    return NotificationListener<ScrollNotification>(
      onNotification: _handleScroll,
      // 画面を読み上げる機能からも、タップと長押しを使えるようにする
      child: Semantics(
        onTap: () => widget.onIntent(ReaderIntent.menu),
        onLongPress: widget.canPin
            ? () => widget.onIntent(ReaderIntent.pin)
            : null,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _recognizer.addPointer,
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              if (zones != null && widget.guideOpacity > 0)
                IgnorePointer(
                  child: TapZoneGuide(
                    config: zones,
                    isVertical: widget.isVertical,
                    opacity: widget.guideOpacity,
                    showLabels: false,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
