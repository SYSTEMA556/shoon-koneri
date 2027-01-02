import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/reading_speed.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/listening_sheet.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_layout.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_motion.dart';
import 'package:novelty/read_aloud/ui/read_aloud_start_button.dart';
import 'package:novelty/read_aloud/ui/reading_fix_sheet.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/reader/reader_frame.dart';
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

/// 読み上げを始めるボタンと、読み上げ中の板（フォークで追加）。
///
/// 読み上げていない間は [ReadAloudStartButton] を置く。押して読み始めると、
/// ボタンそのものが横へ伸びて [ReadAloudBar] に変わる。読み終えると、逆に
/// 縮んでボタンに戻る。端末の「アニメーションを減らす」が入っていれば、
/// 動かさずに切り替える。
class ReadAloudDock extends StatefulWidget {
  /// コンストラクタ。
  const ReadAloudDock({
    required this.controller,
    required this.onStart,
    this.onChooseStart,
    super.key,
  });

  /// 読み上げの操作対象（まだ読み上げていなければ null のことがある）。
  final ReadAloudController? controller;

  /// 始めるボタンを押したとき。
  final VoidCallback onStart;

  /// 始めるボタンを長く押したとき。
  final VoidCallback? onChooseStart;

  @override
  State<ReadAloudDock> createState() => _ReadAloudDockState();
}

class _ReadAloudDockState extends State<ReadAloudDock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _open;
  bool _wasActive = false;

  // 話が替わるなどで操作対象が無くなっても、閉じる動きの間は前のものを出す
  ReadAloudController? _shown;

  bool get _active => widget.controller?.isActive ?? false;

  // 縮みきったら、始めるボタンに戻す
  void _onStatus(AnimationStatus status) {
    if (status.isDismissed && mounted) setState(() {});
  }

  void _follow() {
    final active = _active;
    if (active) _shown = widget.controller;
    if (active == _wasActive) return;
    _wasActive = active;
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = active ? 1 : 0;
    } else {
      unawaited(active ? _open.forward() : _open.reverse());
    }
  }

  @override
  void initState() {
    super.initState();
    // 一度も読み上げずに閉じることもあるので、必ずここで作っておく
    _open = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
      reverseDuration: const Duration(milliseconds: 380),
    )..addStatusListener(_onStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(ReadAloudDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null || (!_active && _open.isDismissed)) {
      return ReadAloudStartButton(
        onPressed: widget.onStart,
        onLongPress: widget.onChooseStart,
      );
    }
    return IgnorePointer(
      // 閉じていく間は、触っても反応させない
      ignoring: !_active,
      child: ReadAloudBar(controller: shown, open: _open),
    );
  }
}

/// 読み上げ中に画面の下に出す板（フォークで追加）。
///
/// 今読んでいる文と、一時停止・速さ・よみがなを修正・30秒戻す・終えるを、
/// 1枚にまとめる。読んでいる間は消さない。文を押すと、全画面の「再生中」
/// 画面が開く。
///
/// [open] は開き具合（0 で始めるボタンの形、1 で開ききった板）。
/// 板が横へ伸びる間に、金の円盤が左へ転がり、波紋が広がり、操作が左から
/// 順に浮かび上がる。
class ReadAloudBar extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudBar({
    required this.controller,
    this.open = kAlwaysCompleteAnimation,
    super.key,
  });

  /// 読み上げの操作対象。
  final ReadAloudController controller;

  /// 開き具合。
  final Animation<double> open;

  static const Curve _grow = Interval(0, 0.62, curve: Curves.easeInOutCubic);

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: ReaderFrame.toolsMaxWidth),
      child: SizedBox(
        height: readAloudBandHeight(context),
        child: Theme(
          data: NoveltyStage.theme(
            fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final full = box.biggest;
              final sizes = ReadAloudBarSizes.of(context);
              final small = sizes.startButtonSize(
                textScaler: MediaQuery.textScalerOf(context),
                maxWidth: full.width,
              );
              return AnimatedBuilder(
                animation: open,
                // 中身はいつも開ききった大きさで並べ、窓の形だけを広げる
                child: OverflowBox(
                  minWidth: full.width,
                  maxWidth: full.width,
                  minHeight: full.height,
                  maxHeight: full.height,
                  child: _BarContent(
                    controller: controller,
                    open: open,
                    layout: ReadAloudOpeningLayout(
                      sizes: sizes,
                      button: small,
                      panel: full,
                    ),
                  ),
                ),
                builder: (context, child) {
                  final grow = _grow.transform(open.value);
                  return Center(
                    child: SizedBox.fromSize(
                      size: Size.lerp(small, full, grow),
                      child: Material(
                        elevation: 4,
                        shadowColor: Colors.black54,
                        borderRadius: BorderRadius.circular(
                          lerpDouble(small.height / 2, NoveltyRadius.m, grow)!,
                        ),
                        color: NoveltyStage.surface,
                        clipBehavior: Clip.antiAlias,
                        child: child,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    ),
  );
}

/// 板の中身。
class _BarContent extends StatelessWidget {
  const _BarContent({
    required this.controller,
    required this.open,
    required this.layout,
  });

  final ReadAloudController controller;
  final Animation<double> open;

  /// 開くときの、部品の位置。
  final ReadAloudOpeningLayout layout;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final position = listeningProgress(c.document, c.index, c.speed).fraction;
    final sizes = layout.sizes;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: CustomPaint(
            painter: ReadAloudRipplePainter(
              open: open,
              center: layout.discInButton,
              discSize: sizes.discSize,
            ),
          ),
        ),
        // 始めるボタンの文字は、開き始めてすぐ薄れる
        Positioned(
          left: layout.labelLeft,
          width: layout.labelWidth,
          top: 0,
          bottom: 0,
          child: AnimatedBuilder(
            animation: open,
            child: const ExcludeSemantics(
              child: IgnorePointer(child: ReadAloudStartLabel()),
            ),
            builder: (context, child) {
              final gone = const Interval(0, 0.28).transform(open.value);
              return gone == 1
                  ? const SizedBox.shrink()
                  : Opacity(opacity: 1 - gone, child: child);
            },
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 本全体のうち、どこまで読み上げたか（開くときは左から伸びる）
            AnimatedBuilder(
              animation: open,
              builder: (context, _) {
                final drawn = const Interval(
                  0.5,
                  1,
                  curve: Curves.easeOutCubic,
                ).transform(open.value);
                return LinearProgressIndicator(
                  value: position * drawn,
                  minHeight: ReadAloudBarSizes.progressHeight,
                  color: NoveltyStage.accent,
                  backgroundColor: NoveltyStage.surfaceHigh.withValues(
                    alpha: drawn,
                  ),
                );
              },
            ),
            Tooltip(
              message: '朗読プレイヤーを開く',
              child: InkWell(
                onTap: () => unawaited(showListeningSheet(context, c)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NoveltySpace.l,
                    ReadAloudBarSizes.sentenceTop,
                    NoveltySpace.l,
                    0,
                  ),
                  child: ReadAloudArrival(
                    open: open,
                    from: 0.4,
                    child: _NowReading(controller: c),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: sizes.toolsHeight,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: ReadAloudBarSizes.toolsLeft,
                  right: NoveltySpace.xs,
                ),
                child: Row(
                  children: [
                    ReadAloudRollingDisc(
                      open: open,
                      travel: layout.discTravel,
                      child: _PlayButton(controller: c),
                    ),
                    const SizedBox(width: NoveltySpace.xs),
                    Expanded(
                      flex: 4,
                      child: ReadAloudArrival(
                        open: open,
                        from: 0.48,
                        child: _SpeedButton(controller: c),
                      ),
                    ),
                    const SizedBox(width: NoveltySpace.s),
                    Expanded(
                      flex: 9,
                      child: ReadAloudArrival(
                        open: open,
                        from: 0.55,
                        child: _FixReadingButton(controller: c),
                      ),
                    ),
                    ReadAloudArrival(
                      open: open,
                      from: 0.62,
                      child: IconButton(
                        icon: const Icon(Icons.replay_30),
                        iconSize: sizes.toolIconSize,
                        color: NoveltyStage.text,
                        tooltip: '約30秒戻る',
                        onPressed: () => unawaited(c.seekBySeconds(-30)),
                      ),
                    ),
                    ReadAloudArrival(
                      open: open,
                      from: 0.68,
                      child: IconButton(
                        icon: const Icon(Icons.close_rounded),
                        iconSize: sizes.toolIconSize,
                        color: NoveltyStage.textDim,
                        tooltip: '読み上げを終える',
                        onPressed: () => unawaited(c.stop()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 一時停止と再開の、金の円盤。
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final sizes = ReadAloudBarSizes.of(context);
    return SizedBox.square(
      dimension: sizes.discSize,
      child: IconButton.filled(
        iconSize: sizes.playIconSize,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: NoveltyStage.accent,
          foregroundColor: NoveltyStage.onAccent,
        ),
        icon: PlayPauseIcon(playing: c.isPlaying),
        tooltip: c.isPlaying ? '一時停止' : '再開',
        onPressed: () => unawaited(c.isPlaying ? c.pause() : c.resume()),
      ),
    );
  }
}

/// 今の速さ。押すと、速さを選ぶシートを出す。
class _SpeedButton extends StatelessWidget {
  const _SpeedButton({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final label = readingSpeedLabel(controller.speed);
    final sizes = ReadAloudBarSizes.of(context);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: NoveltyStage.text,
        side: BorderSide(color: NoveltyStage.textDim.withValues(alpha: 0.5)),
        minimumSize: Size(0, sizes.toolButtonHeight),
        maximumSize: Size(double.infinity, sizes.toolButtonHeight),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NoveltyRadius.s),
        ),
      ),
      onPressed: () => unawaited(showSpeedSheet(context, controller)),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(fontSize: sizes.toolFontSize),
          semanticsLabel: '速さ $label',
        ),
      ),
    );
  }
}

/// 今の文の読みを直すボタン。見つけやすいよう、金色で塗る。
class _FixReadingButton extends StatelessWidget {
  const _FixReadingButton({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final sizes = ReadAloudBarSizes.of(context);
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: NoveltyStage.accent,
        foregroundColor: NoveltyStage.onAccent,
        minimumSize: Size(0, sizes.toolButtonHeight),
        maximumSize: Size(double.infinity, sizes.toolButtonHeight),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NoveltyRadius.s),
        ),
      ),
      onPressed: () => unawaited(showReadingFixSheet(context, controller)),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.edit_outlined, size: 18),
            const SizedBox(width: NoveltySpace.xs),
            Text(
              'よみがなを修正',
              style: TextStyle(fontSize: sizes.toolFontSize),
            ),
          ],
        ),
      ),
    );
  }
}

/// 今読んでいる文（いつも1行ぶんの高さを取る。全文は本文の色で分かる）。
class _NowReading extends StatelessWidget {
  const _NowReading({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final now = controller.currentSegment?.text.trim() ?? '';
    final sizes = ReadAloudBarSizes.of(context);
    return SizedBox(
      height: sizes.sentenceHeight(MediaQuery.textScalerOf(context)),
      child: Align(
        alignment: Alignment.centerLeft,
        // VOICEVOX が使えず端末の声で読んでいるときは知らせる
        child: ValueListenableBuilder<String?>(
          valueListenable: VoicevoxEngine.lastError,
          builder: (context, error, _) => Text(
            error == null ? now : 'VOICEVOX 失敗→端末の声',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            strutStyle: StrutStyle(
              fontSize: sizes.sentenceFontSize,
              height: ReadAloudBarSizes.sentenceLineHeight,
              forceStrutHeight: true,
            ),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: sizes.sentenceFontSize,
              height: ReadAloudBarSizes.sentenceLineHeight,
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
