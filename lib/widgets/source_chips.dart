import 'package:flutter/material.dart';
import 'package:novelty/sites/novel_source.dart';

/// サイトを選ぶ札（フォークで追加・お試し）。
///
/// 選べるサイトを、開かなくても見えるように横へ並べる。
/// 入りきらない画面では、横に払って送れる。
class SourceChips extends StatelessWidget {
  /// コンストラクタ。
  const SourceChips({
    required this.sources,
    required this.selected,
    required this.onChanged,
    this.allLabel,
    this.onAozora,
    this.aozoraSelected = false,
    super.key,
  });

  /// 選べるサイト。
  final List<NovelSource> sources;

  /// 選んでいるサイト（[allLabel] があるときの null は「すべて」）。
  final NovelSource? selected;

  /// 選び直したとき（「すべて」なら null）。
  final ValueChanged<NovelSource?> onChanged;

  /// 「すべて」の札の文字（渡したときだけ、先頭に出す）。
  final String? allLabel;

  /// 「青空文庫」が選ばれたとき（渡したときだけ、最後に出す）。
  final VoidCallback? onAozora;

  /// 「青空文庫」を選んでいるか。
  final bool aozoraSelected;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, VoidCallback onTap, {required bool on}) =>
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(label),
            selected: on,
            onSelected: (_) => onTap(),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (allLabel case final label?)
            chip(label, () => onChanged(null), on: selected == null),
          for (final source in sources)
            chip(
              source.label,
              () => onChanged(source),
              on: !aozoraSelected && selected == source,
            ),
          if (onAozora case final open?)
            chip('青空文庫', open, on: aozoraSelected),
        ],
      ),
    );
  }
}
