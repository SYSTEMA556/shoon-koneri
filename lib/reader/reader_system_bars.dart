/// 読書画面を開いている間、端末のバーを隠す仕組み（フォークで追加）。
///
/// 端末のバー（上の状態バーと、下のナビゲーションバー）の表示は、アプリに
/// 1つしかない状態。部品が1つずつ「作られたら隠す・外れたら出す」と頼むと、
/// 隣の話の部品が外れただけで、読んでいる最中にバーが出てしまう。
/// そこで、状態を「出している」「隠している」の2つで持ち、切り替わる
/// ときだけ端末へ頼む。隠しておきたい画面が1つでもある間は、隠したまま。
///
/// あわせて、隠す前に下のバーが取っていた高さを覚えておく。隠している間は
/// 端末から「余白は 0」と届くが、バーは下の端からのスワイプでまた出てくる。
/// その場所を空けておく帯（reader_frame.dart）の高さに使う。
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/widgets/gesture_shield.dart';

/// 端末のバーの表示の状態。出しているか、隠しているかのどちらか。
@immutable
sealed class SystemBarsState {
  const SystemBarsState();
}

/// 端末のバーを出している（隠しておきたい画面が無い）。
final class SystemBarsShown extends SystemBarsState {
  /// コンストラクタ。
  const SystemBarsShown();
}

/// 端末のバーを隠している（隠しておきたい画面がある）。
final class SystemBarsHidden extends SystemBarsState {
  /// 1つの画面が隠したがって、隠し始めた状態。
  const SystemBarsHidden({required this.bottomBarHeight}) : _otherScreens = 0;

  const SystemBarsHidden._({
    required this.bottomBarHeight,
    required int otherScreens,
  }) : _otherScreens = otherScreens;

  /// 隠す前に、端末の下のバーが取っていた高さ。
  ///
  /// バーの無い端末では 0。「隠していない」は [SystemBarsShown] で表すので、
  /// ここの 0 は高さの 0 だけを意味する。
  final double bottomBarHeight;

  // 隠し始めた画面のほかに、隠しておきたい画面の数
  final int _otherScreens;

  /// 隠しておきたい画面が、これで最後か（これが取り下げたら、バーを出す）。
  bool get isLastScreen => _otherScreens == 0;

  // 隠しておきたい画面が1つ増えた
  SystemBarsHidden _joined() => SystemBarsHidden._(
    bottomBarHeight: bottomBarHeight,
    otherScreens: _otherScreens + 1,
  );

  // 隠しておきたい画面が1つ減った（最後の1つでは呼ばない）
  SystemBarsHidden _left() => SystemBarsHidden._(
    bottomBarHeight: bottomBarHeight,
    otherScreens: _otherScreens - 1,
  );
}

/// 端末のバーの表示に関わる出来事。
@immutable
sealed class SystemBarsEvent {
  const SystemBarsEvent();
}

/// 画面が、バーを隠しておくよう頼んだ。
final class SystemBarsHeld extends SystemBarsEvent {
  /// コンストラクタ。
  const SystemBarsHeld({required this.bottomBarHeight});

  /// 頼んだ時点で、端末の下のバーが取っている高さ。
  final double bottomBarHeight;
}

/// 画面が、頼みを取り下げた。
final class SystemBarsReleased extends SystemBarsEvent {
  /// コンストラクタ。
  const SystemBarsReleased();
}

/// 出来事のあとの状態と、端末へ頼む表示モード（頼まなくてよければ null）。
typedef SystemBarsStep = ({SystemBarsState state, SystemUiMode? request});

/// 端末のバーの状態を、出来事で書き換える（書き換えるのはこの関数だけ）。
SystemBarsStep reduceSystemBars(SystemBarsState state, SystemBarsEvent event) {
  switch ((state, event)) {
    // 出している所へ、画面が隠したがった：隠す。そのときのバーの高さを覚える
    case (SystemBarsShown(), SystemBarsHeld(:final bottomBarHeight)):
      return (
        state: SystemBarsHidden(bottomBarHeight: bottomBarHeight),
        request: SystemUiMode.immersiveSticky,
      );
    // もう隠している所へ、別の画面が加わった：隠したまま。
    // 今届いている高さは隠したあとのものなので、覚え直さない
    case (final SystemBarsHidden hidden, SystemBarsHeld()):
      return (state: hidden._joined(), request: null);
    // 最後の画面が取り下げた：出す
    case (SystemBarsHidden(isLastScreen: true), SystemBarsReleased()):
      return (
        state: const SystemBarsShown(),
        request: SystemUiMode.edgeToEdge,
      );
    // ほかの画面が残っている：隠したまま
    case (final SystemBarsHidden hidden, SystemBarsReleased()):
      return (state: hidden._left(), request: null);
    // 出しているのに取り下げが来た：何もしない
    case (SystemBarsShown(), SystemBarsReleased()):
      return (state: state, request: null);
  }
}

/// 端末のバーの表示の状態を持ち、切り替わるときに端末へ頼む。
class ReaderSystemBars {
  SystemBarsState _state = const SystemBarsShown();

  /// 隠れている下のバーのために、空けておく高さ。
  ///
  /// 隠している間は、隠す前にバーが取っていた高さ（隠し始めた画面が伝えた
  /// 値のまま変わらない）。出している間は、隠れているバーが無いので 0。
  double get hiddenBottomBarHeight => switch (_state) {
    SystemBarsShown() => 0,
    SystemBarsHidden(:final bottomBarHeight) => bottomBarHeight,
  };

  /// バーを隠しておくよう頼む。返ってきた関数を呼ぶと、頼みを取り下げる
  /// （2回呼んでも、1回ぶんしか数えない）。
  ///
  /// [bottomBarHeight] は、今、端末の下のバーが取っている高さ。
  VoidCallback hold({double bottomBarHeight = 0}) {
    _dispatch(SystemBarsHeld(bottomBarHeight: bottomBarHeight));
    var released = false;
    return () {
      if (released) return;
      released = true;
      _dispatch(const SystemBarsReleased());
    };
  }

  // 状態を書き換えるのはここだけ
  void _dispatch(SystemBarsEvent event) {
    final step = reduceSystemBars(_state, event);
    _state = step.state;
    final mode = step.request;
    if (mode != null) unawaited(_apply(mode));
  }

  Future<void> _apply(SystemUiMode mode) async {
    try {
      await SystemChrome.setEnabledSystemUIMode(mode);
    } on PlatformException catch (e, s) {
      // 切り替えられない端末でも、読書は続けられるようにする
      debugPrint('端末のバーの表示を切り替えられませんでした: $e\n$s');
    }
  }
}

/// 端末のバーの表示の状態の持ち主（アプリに1つ）。
final readerSystemBarsProvider = Provider<ReaderSystemBars>(
  (ref) => ReaderSystemBars(),
);

/// この画面を開いている間、端末のバーを隠す。
///
/// 返すのは、隠れている下のバーのために空けておく高さ（隠す前にバーが
/// 取っていた高さ）。読書画面の枠（reader_frame.dart）に渡して、下の帯の
/// 高さに使う。
///
/// 読書画面の build の先頭で1回だけ呼ぶ。本文の部品の側では呼ばない
/// （前後の話のぶんも同時に作られ、数が合わなくなるため）。
double useReaderSystemBars(WidgetRef ref) {
  final bars = ref.watch(readerSystemBarsProvider);
  // 端末から届いている値をそのまま読む。MediaQuery を通すと、バーが隠れて
  // 余白が変わるたびに、読書画面の全体を作り直すことになる
  final view = View.of(useContext());
  final bottomBarHeight =
      systemBottomBarHeight(
        viewPaddingBottom: view.viewPadding.bottom,
        gestureInsetBottom: view.systemGestureInsets.bottom,
      ) /
      view.devicePixelRatio;
  // 効果は最初の build の中で走るので、下で読む値はもう覚えたあとのもの
  useEffect(() => bars.hold(bottomBarHeight: bottomBarHeight), [bars]);
  return bars.hiddenBottomBarHeight;
}
