import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_layout.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 読み上げを始める大きなボタン（フォークで追加）。
///
/// 読み上げていない間、本文の下に置く。押すとすぐ読み始める。
/// 絵だけの小さなボタンでは気づきにくいので、文字を付けて目立たせる。
class ReadAloudStartButton extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudStartButton({
    required this.onPressed,
    this.onLongPress,
    super.key,
  });

  /// 押したとき（今見えている所から読み始める）。
  final VoidCallback onPressed;

  /// 長く押したとき（どこから読むかを選ぶ）。
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Center(
    child: LayoutBuilder(
      builder: (context, box) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: NoveltyStage.surface,
          foregroundColor: NoveltyStage.accent,
          fixedSize: readAloudStartButtonSize(context, box.maxWidth),
          padding: EdgeInsets.zero,
          elevation: 4,
          shadowColor: Colors.black54,
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        onLongPress: onLongPress,
        child: const Row(
          children: [
            SizedBox(width: readAloudDiscInset),
            SizedBox.square(
              dimension: readAloudDiscSize,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: NoveltyStage.accent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 28,
                  color: NoveltyStage.onAccent,
                ),
              ),
            ),
            Expanded(child: ReadAloudStartLabel()),
          ],
        ),
      ),
    ),
  );
}

/// 始めるボタンの文字。板が開くときは、薄れて消える。
class ReadAloudStartLabel extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudStartLabel({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(NoveltySpace.s, 0, NoveltySpace.l, 0),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '読み上げ',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: readAloudStartFontSize(context),
            fontWeight: FontWeight.w700,
            color: NoveltyStage.accent,
          ),
        ),
      ),
    ),
  );
}
