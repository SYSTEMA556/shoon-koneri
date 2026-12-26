/// 読書画面の指の受け口（フォークで追加）。
///
/// 本文の上の指の動きをここ1か所で受け、何の操作かは `reader_touch.dart` の
/// 純粋な規則に決めさせる。ここにあるのは「指の動きを記録にする」ことと、
/// 「ほかの部品（スクロールやボタン）と取り合わない」ことだけ。
library;

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:novelty/reader/reader_appearance.dart';
import 'package:novelty/reader/reader_touch.dart';
import 'package:novelty/reader/tap_zone_guide.dart';

/// 指1本が触れてから離れるまでを追い、ほかの部品が受け取らなかったときだけ
/// その記録を渡す認識器。
///
/// 標準のタップの認識と違い、指が動いても自分からは降りない。
/// スクロールなどが指を受け取れば負けて [onCancel] を、
/// 誰も受け取らないまま指が離れれば勝って [onEnd] を呼ぶ。
/// 自分から勝ちを取りに行かないので、ほかの部品の動きは変えない。
class TouchTraceRecognizer extends OneSequenceGestureRecognizer {
  /// コンストラクタ。マウスは主ボタン（左）だけを見る。
  TouchTraceRecognizer({super.debugOwner})
    : super(allowedButtonsFilter: (buttons) => buttons == kPrimaryButton);

  /// 指が触れた（まだ誰が受け取るかは決まっていない）。
  VoidCallback? onDown;

  /// ほかの部品が受け取った、または取り消された。
  VoidCallback? onCancel;

  /// 誰にも受け取られないまま、指が離れた。
  ///
  /// 渡す記録の [TouchTrace.contentWasMoving] は常に false
  /// （本文が動いていたかは、受け取る側が足す）。
  ValueChanged<TouchTrace>? onEnd;

  // 追っている指（追っていなければ null）
  int? _pointer;
  Offset _down = Offset.zero;
  Offset _downGlobal = Offset.zero;
  Duration _downTime = Duration.zero;
  Offset _up = Offset.zero;
  Duration _upTime = Duration.zero;
  double _travel = 0;
  // アリーナで勝ったか・指が離れたか（両方そろったら記録を渡す）
  bool _won = false;
  bool _lifted = false;

  /// 追っている指が、触れた場所から最も離れたときの距離。
  double get travel => _travel;

  @override
  String get debugDescription => 'touch trace';

  // 2本目の指は受け付けない（受け付けなかった指は、追っている指も取り消す）
  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _pointer == null && super.isPointerAllowed(event);

  @override
  void handleNonAllowedPointer(PointerDownEvent event) {
    super.handleNonAllowedPointer(event);
    // すでに勝っていると、アリーナからは取り消しが来ないので自分で取り消す
    final pointer = _pointer;
    if (pointer != null) {
      stopTrackingPointer(pointer);
      _cancel();
    }
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _pointer = event.pointer;
    _down = event.localPosition;
    _downGlobal = event.position;
    _downTime = event.timeStamp;
    _up = _down;
    _upTime = _downTime;
    _travel = 0;
    _won = false;
    _lifted = false;
    super.addAllowedPointer(event);
    final callback = onDown;
    if (callback != null) invokeCallback<void>('onDown', callback);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      _trackTravel(event.position);
    } else if (event is PointerUpEvent) {
      _trackTravel(event.position);
      _up = event.localPosition;
      _upTime = event.timeStamp;
      _lifted = true;
      stopTrackingPointer(event.pointer);
      // まだ勝敗が付いていなければ、このあとアリーナが決める
      if (_won) _finish();
    } else if (event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
      _cancel();
    }
  }

  void _trackTravel(Offset position) {
    final distance = (position - _downGlobal).distance;
    if (distance > _travel) _travel = distance;
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _pointer) return;
    _won = true;
    if (_lifted) _finish();
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer != _pointer) return;
    stopTrackingPointer(pointer);
    _cancel();
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  void _finish() {
    final pointer = _pointer;
    if (pointer == null) return;
    _pointer = null;
    final trace = TouchTrace(
      down: _down,
      up: _up,
      travel: _travel,
      held: _upTime - _downTime,
    );
    // 勝負は付いているので、アリーナへの登録の後始末だけになる
    resolvePointer(pointer, GestureDisposition.accepted);
    final callback = onEnd;
    if (callback != null) {
      invokeCallback<void>('onEnd', () => callback(trace));
    }
  }

  void _cancel() {
    final pointer = _pointer;
    if (pointer == null) return;
    _pointer = null;
    resolvePointer(pointer, GestureDisposition.rejected);
    final callback = onCancel;
    if (callback != null) invokeCallback<void>('onCancel', callback);
  }
}

/// 読書画面の本文の上に置く、指の受け口。
///
/// タップ・長押し・ページ送りの動きを [ReaderIntent] にして [onIntent] へ渡す。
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

  /// 本文。
  final Widget child;

  @override
  State<ReaderTouchSurface> createState() => _ReaderTouchSurfaceState();
}

class _ReaderTouchSurfaceState extends State<ReaderTouchSurface> {
  late final TouchTraceRecognizer _recognizer =
      TouchTraceRecognizer(debugOwner: this)
        ..onDown = _handleDown
        ..onCancel = _stopArming
        ..onEnd = _handleEnd;

  ReaderTouchRules _rules = const ReaderTouchRules();

  // 指で流されて動いている最中のスクロール（部品ごと）
  final Set<BuildContext> _userScrolls = {};
  // 指で流した動きが、今の処理の中で止まったか
  bool _justStopped = false;
  // 今追っている指が触れたとき、本文が動いていたか
  bool _contentWasMoving = false;
  // 長押しの合図を出すまでの待ち
  Timer? _armTimer;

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
    _armTimer?.cancel();
    _recognizer
      ..onDown = null
      ..onCancel = null
      ..onEnd = null
      ..dispose();
    super.dispose();
  }

  bool _handleScroll(ScrollNotification notification) {
    final source = notification.context;
    if (source == null) return false;
    if (notification is ScrollStartNotification) {
      // 指で動かし始めたものだけを数える（ページ送りなど自分の動きは数えない）
      if (notification.dragDetails != null) _userScrolls.add(source);
    } else if (notification is ScrollEndNotification) {
      if (_userScrolls.remove(source)) {
        // 触れて止めたときは、止まった知らせのほうが「触れた」より先に届く。
        // 同じ処理の中で届く「触れた」に伝わるよう、処理が終わるまで覚えておく
        _justStopped = true;
        scheduleMicrotask(() => _justStopped = false);
      }
    }
    return false;
  }

  void _handleDown() {
    // 動いている途中で画面から外れた部品は、止まった知らせが来ない
    _userScrolls.removeWhere((source) => !source.mounted);
    _contentWasMoving = _userScrolls.isNotEmpty || _justStopped;
    _stopArming();
    if (widget.canPin && !_contentWasMoving) {
      _armTimer = Timer(_rules.longPress, _handleArmed);
    }
  }

  // 長押しになった（このまま離せばしおりになる）ことを、軽い振動で知らせる
  void _handleArmed() {
    _armTimer = null;
    if (_rules.isLongPress(
      travel: _recognizer.travel,
      held: _rules.longPress,
    )) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  void _stopArming() {
    _armTimer?.cancel();
    _armTimer = null;
  }

  void _handleEnd(TouchTrace trace) {
    _stopArming();
    final size = context.size;
    if (size == null) return;
    final intent = resolveReaderTouch(
      TouchTrace(
        down: trace.down,
        up: trace.up,
        travel: trace.travel,
        held: trace.held,
        contentWasMoving: _contentWasMoving,
      ),
      size: size,
      zones: widget.zones,
      isVertical: widget.isVertical,
      canPin: widget.canPin,
      rules: _rules,
    );
    if (intent != ReaderIntent.none) widget.onIntent(intent);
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
