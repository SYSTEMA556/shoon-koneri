/// 読書画面を開いている間、端末のバーを隠す仕組み（フォークで追加）。
///
/// 端末のバー（上の状態バーと、下のナビゲーションバー）の表示は、アプリに
/// 1つしかない状態。部品が1つずつ「作られたら隠す・外れたら出す」と頼むと、
/// 隣の話の部品が外れただけで、読んでいる最中にバーが出てしまう。
/// そこで、隠しておきたい画面の数をここ1か所で数え、数が 0 と 1 の間を
/// またいだときだけ端末へ頼む。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// バーを隠しておきたい画面の数が [before] から [after] に変わったとき、
/// 端末へ頼む表示モード（頼まなくてよければ null）。
SystemUiMode? systemBarsModeFor({required int before, required int after}) {
  if (before == 0 && after > 0) return SystemUiMode.immersiveSticky;
  if (before > 0 && after == 0) return SystemUiMode.edgeToEdge;
  return null;
}

/// 端末のバーを隠しておきたい画面の数を数える。
class ReaderSystemBars {
  int _holders = 0;

  /// バーを隠しておくよう頼む。返ってきた関数を呼ぶと、頼みを取り下げる
  /// （2回呼んでも、1回ぶんしか数えない）。
  VoidCallback hold() {
    _change(1);
    var released = false;
    return () {
      if (released) return;
      released = true;
      _change(-1);
    };
  }

  // 数を書き換えるのはここだけ
  void _change(int delta) {
    final before = _holders;
    _holders = before + delta;
    final mode = systemBarsModeFor(before: before, after: _holders);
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

/// 端末のバーを隠しておきたい画面の数（アプリに1つ）。
final readerSystemBarsProvider = Provider<ReaderSystemBars>(
  (ref) => ReaderSystemBars(),
);

/// この画面を開いている間、端末のバーを隠す。
///
/// 読書画面の build の先頭で1回だけ呼ぶ。本文の部品の側では呼ばない
/// （前後の話のぶんも同時に作られ、数が合わなくなるため）。
void useReaderSystemBars(WidgetRef ref) {
  final bars = ref.watch(readerSystemBarsProvider);
  useEffect(bars.hold, [bars]);
}
