/// 読書画面で、端末のバーを隠す仕組み（フォークで追加）。
///
/// 端末のバー（上の状態バーと、下のナビゲーションバー）の表示は、アプリに
/// 1つしかない状態。部品が1つずつ「作られたら隠す・外れたら出す」と頼むと、
/// 隣の話の部品が外れただけで、読んでいる最中にバーが出てしまう。
/// そこで、状態を「出している」「隠している」の2つで持ち、切り替わる
/// ときだけ端末へ頼む。隠しておきたい画面が1つでもある間は、隠したまま。
///
/// 読書画面は、読んでいる間だけ隠すよう頼む。操作バーを出している間は
/// 頼まないので、端末のバーも一緒に出てくる。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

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
  const SystemBarsHidden() : _otherScreens = 0;

  const SystemBarsHidden._({required int otherScreens})
    : _otherScreens = otherScreens;

  // 隠し始めた画面のほかに、隠しておきたい画面の数
  final int _otherScreens;

  /// 隠しておきたい画面が、これで最後か（これが取り下げたら、バーを出す）。
  bool get isLastScreen => _otherScreens == 0;

  // 隠しておきたい画面が1つ増えた
  SystemBarsHidden _joined() =>
      SystemBarsHidden._(otherScreens: _otherScreens + 1);

  // 隠しておきたい画面が1つ減った（最後の1つでは呼ばない）
  SystemBarsHidden _left() =>
      SystemBarsHidden._(otherScreens: _otherScreens - 1);
}

/// 端末のバーの表示に関わる出来事。
@immutable
sealed class SystemBarsEvent {
  const SystemBarsEvent();
}

/// 画面が、バーを隠しておくよう頼んだ。
final class SystemBarsHeld extends SystemBarsEvent {
  /// コンストラクタ。
  const SystemBarsHeld({this.keepsNavigation = false});

  /// 下のナビゲーションバー（戻るボタンなど）は、出したままにするか。
  final bool keepsNavigation;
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
    // 出している所へ、画面が隠したがった：隠す
    case (SystemBarsShown(), SystemBarsHeld(:final keepsNavigation)):
      return (
        state: const SystemBarsHidden(),
        // manual は、下のナビゲーションバーだけを出す（_apply）
        request: keepsNavigation
            ? SystemUiMode.manual
            : SystemUiMode.immersiveSticky,
      );
    // もう隠している所へ、別の画面が加わった：隠したまま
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

  /// バーを隠しておくよう頼む。返ってきた関数を呼ぶと、頼みを取り下げる
  /// （2回呼んでも、1回ぶんしか数えない）。
  ///
  /// [keepsNavigation] なら、上の状態バーだけを隠す。
  VoidCallback hold({bool keepsNavigation = false}) {
    _dispatch(SystemBarsHeld(keepsNavigation: keepsNavigation));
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
      await SystemChrome.setEnabledSystemUIMode(
        mode,
        overlays: mode == SystemUiMode.manual
            ? const [SystemUiOverlay.bottom]
            : null,
      );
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

/// [hidden] の間、端末のバーを隠す。
///
/// 読書画面は、読んでいる間（操作バーを出していない間）を [hidden] にする。
/// 操作バーを出すと、端末のバーも一緒に出てくる。
///
/// [keepsNavigation] なら、下のナビゲーションバーは出したままにする。
///
/// 読書画面の build で1回だけ呼ぶ。本文の部品の側では呼ばない
/// （前後の話のぶんも同時に作られ、数が合わなくなるため）。
void useReaderSystemBars(
  WidgetRef ref, {
  required bool hidden,
  bool keepsNavigation = false,
}) {
  final bars = ref.watch(readerSystemBarsProvider);
  useEffect(
    () => hidden ? bars.hold(keepsNavigation: keepsNavigation) : null,
    [bars, hidden, keepsNavigation],
  );
}
