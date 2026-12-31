import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/reading_speed.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/listening_sheet.dart';
import 'package:novelty/read_aloud/ui/reading_fix_sheet.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/motion.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 画面を消さない設定を切り替える（失敗しても読書は続けられるため無視する）。
Future<void> setReaderWakelock({required bool enabled}) async {
  try {
    await WakelockPlus.toggle(enable: enabled);
  } on Object catch (e) {
    debugPrint('Failed to toggle wakelock: $e');
  }
}

/// 閲覧設定の読み上げの項目（速さ・高さ・演技・声）を [controller] に反映する。
void applyReadAloudSettings(
  ReadAloudController controller,
  AppSettings? settings,
) {
  String? voice(String? name) =>
      name == null || name.isEmpty ? null : name;
  controller.setVoice(
    rate: settings?.ttsRate ?? 0.5,
    pitch: settings?.ttsPitch ?? 1,
    acting: (settings?.ttsActing ?? 60) / 100,
    narrationVoice: voice(settings?.ttsNarrationVoice),
    dialogueVoice: voice(settings?.ttsDialogueVoice),
    // 標準は2文先、全力は最大8文先まで作り溜める（実際の深さは Android 側が決める）
    prefetchAhead: (settings?.ttsPerformance ?? 1) == 0 ? 2 : 8,
  );
  unawaited(
    VoicevoxBridge.configure(
      performance: settings?.ttsPerformance ?? 1,
      cacheMb: settings?.ttsCacheMb ?? 300,
    ),
  );
}

const double _sentenceFontSize = 15;
const double _sentenceLineHeight = 1.4;

/// 今の文（2行ぶん）の高さ。端末の文字の大きさに合わせる。
double _sentenceHeight(BuildContext context) {
  final size = MediaQuery.textScalerOf(context).scale(_sentenceFontSize);
  return math.max(48, (size * _sentenceLineHeight * 2).ceilToDouble() + 2);
}

/// 読み上げの帯とボタンの高さ。
///
/// どちらも同じ高さにして、読み上げを始めても本文の枠が動かないようにする。
double readAloudBandHeight(BuildContext context) =>
    _sentenceHeight(context) + 15;

/// 読み上げを始める大きなボタン（フォークで追加）。
///
/// 読み上げていない間、本文の下に置く。押すとすぐ読み始め、読み始めると
/// 同じ場所が [ReadAloudBar] に変わる。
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
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).shortestSide >= 600;
    return Center(
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: NoveltyStage.surface,
          foregroundColor: NoveltyStage.accent,
          minimumSize: Size(wide ? 260 : 200, readAloudBandHeight(context)),
          textStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: wide ? 24 : 18,
            fontWeight: FontWeight.w700,
          ),
          shape: const StadiumBorder(),
        ),
        icon: Icon(Icons.play_arrow_rounded, size: wide ? 40 : 30),
        label: const Text('読み上げ'),
        onPressed: onPressed,
        onLongPress: onLongPress,
      ),
    );
  }
}

/// 読み上げ中に画面の下に出す帯（フォークで追加）。
///
/// 今読んでいる文と、一時停止・30秒戻す・終えるだけを置く。読んでいる間は
/// 消さない。文の長さで高さが変わると本文の枠も動いてしまうので、
/// いつも2行ぶんの高さを取る。押すと、全画面の「再生中」画面が開く。
class ReadAloudBar extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudBar({required this.controller, super.key});

  /// 読み上げの操作対象。
  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final position = listeningProgress(c.document, c.index, c.speed).fraction;
    return _Panel(
      onTap: () => unawaited(showListeningSheet(context, c)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 本全体のうち、どこまで読み上げたか
          LinearProgressIndicator(
            value: position,
            minHeight: 3,
            color: NoveltyStage.accent,
            backgroundColor: NoveltyStage.surfaceHigh,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 0, 6),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 48,
                  child: IconButton.filled(
                    iconSize: 28,
                    style: IconButton.styleFrom(
                      backgroundColor: NoveltyStage.accent,
                      foregroundColor: NoveltyStage.onAccent,
                    ),
                    icon: PlayPauseIcon(playing: c.isPlaying),
                    tooltip: c.isPlaying ? '一時停止' : '再開',
                    onPressed: () => unawaited(
                      c.isPlaying ? c.pause() : c.resume(),
                    ),
                  ),
                ),
                const SizedBox(width: NoveltySpace.m),
                Expanded(
                  child: Tooltip(
                    message: '朗読プレイヤーを開く',
                    child: _NowReading(controller: c),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.replay_30),
                  color: NoveltyStage.text,
                  tooltip: '約30秒戻る',
                  onPressed: () => unawaited(c.seekBySeconds(-30)),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  color: NoveltyStage.textDim,
                  tooltip: '読み上げを終える',
                  onPressed: () => unawaited(c.stop()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 読み上げ中の、ときどき使う操作（フォークで追加）。
///
/// 本文を押して操作バーを出したときだけ、帯の上に出す。
class ReadAloudTools extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudTools({required this.controller, super.key});

  /// 読み上げの操作対象。
  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return _Panel(
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: NoveltySpace.s,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.speed),
              label: Text('速さ ${readingSpeedLabel(c.speed)}'),
              onPressed: () => unawaited(showSpeedSheet(context, c)),
            ),
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined),
              label: const Text('読みを直す'),
              onPressed: () => unawaited(showReadingFixSheet(context, c)),
            ),
          ],
        ),
      ),
    );
  }
}

/// 読み上げの操作を載せる、角の丸い暗い板。
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Theme(
        data: NoveltyStage.theme(
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
        ),
        child: Material(
          elevation: 4,
          shadowColor: Colors.black54,
          borderRadius: BorderRadius.circular(NoveltyRadius.m),
          color: NoveltyStage.surface,
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: child),
        ),
      ),
    ),
  );
}

/// 今読んでいる文（いつも2行ぶんの高さを取る）。
class _NowReading extends StatelessWidget {
  const _NowReading({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final now = controller.currentSegment?.text.trim() ?? '';
    return SizedBox(
      height: _sentenceHeight(context),
      child: Align(
        alignment: Alignment.centerLeft,
        // VOICEVOX が使えず端末の声で読んでいるときは知らせる
        child: ValueListenableBuilder<String?>(
          valueListenable: VoicevoxEngine.lastError,
          builder: (context, error, _) => Text(
            error == null ? now : 'VOICEVOX 失敗→端末の声',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            strutStyle: const StrutStyle(
              fontSize: _sentenceFontSize,
              height: _sentenceLineHeight,
              forceStrutHeight: true,
            ),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: _sentenceFontSize,
              height: _sentenceLineHeight,
              color: error == null
                  ? NoveltyStage.text
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ),
      ),
    );
  }
}

/// 読み上げの開始位置の選択肢。
class ReadAloudStartOption {
  /// コンストラクタ。
  const ReadAloudStartOption({
    required this.icon,
    required this.title,
    required this.segmentIndex,
    this.subtitle,
  });

  /// アイコン。
  final IconData icon;

  /// 表示名。
  final String title;

  /// 補足。
  final String? subtitle;

  /// 読み始める文の番号。
  final int segmentIndex;
}

/// どこから読み上げるかを選ぶシートを出し、選ばれた文の番号を返す。
///
/// キャンセルなら null。
Future<int?> showReadAloudStartSheet(
  BuildContext context,
  List<ReadAloudStartOption> options,
) {
  return showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'どこから読み上げますか？',
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          for (final option in options)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(
                option.icon,
                color: Theme.of(sheetContext).colorScheme.primary,
              ),
              title: Text(
                option.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: option.subtitle == null ? null : Text(option.subtitle!),
              onTap: () => Navigator.pop(sheetContext, option.segmentIndex),
            ),
        ],
      ),
    ),
  );
}

/// 読み上げる文が無いことを知らせる。
void showNothingToReadAloud(BuildContext context) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('読み上げる文がありません')));
}

/// [document] を見ている位置（全体の割合）から読むときの文の番号。
int segmentIndexForFraction(SpeechDocument document, double fraction) =>
    document.segmentIndexAtProgress(fraction);
