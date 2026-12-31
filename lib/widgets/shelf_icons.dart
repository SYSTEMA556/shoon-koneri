/// 本棚を表す絵（フォークで追加）。
///
/// 下のタブ・「本棚に入れる」ボタン・一覧の印で、同じ絵を使う。
/// 本棚と関係の無いボタンには使わない（同じ場所へ行くと思わせるため）。
library;

import 'package:flutter/material.dart';

/// 本棚の絵。
abstract final class ShelfIcons {
  /// まだ入れていない（タブでは、選んでいない）。
  static const IconData outlined = Icons.auto_stories_outlined;

  /// 入れてある（タブでは、選んでいる）。
  static const IconData filled = Icons.auto_stories;
}
