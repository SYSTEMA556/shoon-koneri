import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/reading_speed.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/listening_sheet.dart';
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

const double _sentenceFontSize = 14;
const double _sentenceLineHeight = 1.4;

// 板の中の寸法。上から、進み具合の線・今の文・操作の列
const double _progressHeight = 3;
const double _sentenceTop = 7;
const double _toolsHeight = 52;
const double _toolsLeft = 8;
const double _touchSize = 48;

// 金の円盤（再生・一時停止）の大きさと、始めるボタンの中での左の余白
const double _discSize = 44;
const double _discInset = 6;

/// 今の文（1行ぶん）の高さ。端末の文字の大きさに合わせる。
double _sentenceHeight(BuildContext context) {
  final size = MediaQuery.textScalerOf(context).scale(_sentenceFontSize);
  return (size * _sentenceLineHeight).ceilToDouble() + 1;
}

/// 読み上げの板とボタンのために空ける高さ。
///
/// 読み上げていない間も同じ高さを空けておき、読み上げを始めても本文の枠が
/// 動かないようにする（縦書きのページ送りでは、枠が変わると全ページを
/// 分割し直すことになる）。
double readAloudBandHeight(BuildContext context) =>
    _progressHeight + _sentenceTop + _sentenceHeight(context) + _toolsHeight;

bool _isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).shortestSide >= 600;

double _startFontSize(BuildContext context) => _isWide(context) ? 22 : 18;

/// 始めるボタンの大きさ。板が開くときの、最初の形にもなる。
Size _startButtonSize(BuildContext context, double maxWidth) {
  final wide = _isWide(context);
  final text = MediaQuery.textScalerOf(context).scale(_startFontSize(context));
  final needed = _discInset + _discSize + text * 4 + 40;
  return Size(
    math.min(maxWidth, math.max(wide ? 240 : 200, needed)),
    wide ? 64 : 56,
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
          fixedSize: _startButtonSize(context, box.maxWidth),
          padding: EdgeInsets.zero,
          elevation: 4,
          shadowColor: Colors.black54,
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        onLongPress: onLongPress,
        child: const Row(
          children: [
            SizedBox(width: _discInset),
            SizedBox.square(
              dimension: _discSize,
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
            Expanded(child: _StartLabel()),
          ],
        ),
      ),
    ),
  );
}

/// 始めるボタンの文字。板が開くときは、薄れて消える。
class _StartLabel extends StatelessWidget {
  const _StartLabel();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(NoveltySpace.s, 0, NoveltySpace.l, 0),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '読み上げ',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: _startFontSize(context),
            fontWeight: FontWeight.w700,
            color: NoveltyStage.accent,
          ),
        ),
      ),
    ),
  );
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
              final small = _startButtonSize(context, full.width);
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
                    full: full,
                    small: small,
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
    required this.full,
    required this.small,
  });

  final ReadAloudController controller;
  final Animation<double> open;

  /// 開ききった板の大きさ。
  final Size full;

  /// 始めるボタンの大きさ。
  final Size small;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final position = listeningProgress(c.document, c.index, c.speed).fraction;
    final startLeft = (full.width - small.width) / 2;
    // 円盤の真ん中。始めるボタンの中の場所と、板の中の場所
    final discFrom = Offset(
      startLeft + _discInset + _discSize / 2,
      full.height / 2,
    );
    final discTo = Offset(
      _toolsLeft + _touchSize / 2,
      full.height - _toolsHeight / 2,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: CustomPaint(
            painter: _RipplePainter(open: open, center: discFrom),
          ),
        ),
        // 始めるボタンの文字は、開き始めてすぐ薄れる
        Positioned(
          left: startLeft + _discInset + _discSize,
          width: small.width - _discInset - _discSize,
          top: 0,
          bottom: 0,
          child: AnimatedBuilder(
            animation: open,
            child: const ExcludeSemantics(
              child: IgnorePointer(child: _StartLabel()),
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
                  minHeight: _progressHeight,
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
                    _sentenceTop,
                    NoveltySpace.l,
                    0,
                  ),
                  child: _Arrive(
                    open: open,
                    from: 0.4,
                    child: _NowReading(controller: c),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: _toolsHeight,
              child: Padding(
                padding: const EdgeInsets.only(left: _toolsLeft, right: 4),
                child: Row(
                  children: [
                    _RollingDisc(
                      open: open,
                      travel: discFrom - discTo,
                      child: _PlayButton(controller: c),
                    ),
                    const SizedBox(width: NoveltySpace.xs),
                    Expanded(
                      flex: 4,
                      child: _Arrive(
                        open: open,
                        from: 0.48,
                        child: _SpeedButton(controller: c),
                      ),
                    ),
                    const SizedBox(width: NoveltySpace.s),
                    Expanded(
                      flex: 9,
                      child: _Arrive(
                        open: open,
                        from: 0.55,
                        child: _FixReadingButton(controller: c),
                      ),
                    ),
                    _Arrive(
                      open: open,
                      from: 0.62,
                      child: IconButton(
                        icon: const Icon(Icons.replay_30),
                        color: NoveltyStage.text,
                        tooltip: '約30秒戻る',
                        onPressed: () => unawaited(c.seekBySeconds(-30)),
                      ),
                    ),
                    _Arrive(
                      open: open,
                      from: 0.68,
                      child: IconButton(
                        icon: const Icon(Icons.close_rounded),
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
    return SizedBox.square(
      dimension: _touchSize,
      child: IconButton.filled(
        iconSize: 26,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: NoveltyStage.accent,
          foregroundColor: NoveltyStage.onAccent,
          fixedSize: const Size.square(_discSize),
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
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: NoveltyStage.text,
        side: BorderSide(color: NoveltyStage.textDim.withValues(alpha: 0.5)),
        minimumSize: const Size(0, 36),
        maximumSize: const Size(double.infinity, 36),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NoveltyRadius.s),
        ),
      ),
      onPressed: () => unawaited(showSpeedSheet(context, controller)),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, semanticsLabel: '速さ $label'),
      ),
    );
  }
}

/// 今の文の読みを直すボタン。見つけやすいよう、金色で塗る。
class _FixReadingButton extends StatelessWidget {
  const _FixReadingButton({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: NoveltyStage.accent,
      foregroundColor: NoveltyStage.onAccent,
      minimumSize: const Size(0, 36),
      maximumSize: const Size(double.infinity, 36),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NoveltyRadius.s),
      ),
    ),
    onPressed: () => unawaited(showReadingFixSheet(context, controller)),
    child: const FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.edit_outlined, size: 18),
          SizedBox(width: NoveltySpace.xs),
          Text('よみがなを修正'),
        ],
      ),
    ),
  );
}

/// 板が開くとき、[from] から順に、下から弾んで浮かび上がる部品。
class _Arrive extends StatelessWidget {
  const _Arrive({required this.open, required this.from, required this.child});

  final Animation<double> open;

  /// 浮かび上がり始める、開き具合。
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: open,
    child: child,
    builder: (context, child) {
      final t = Interval(from, from + 0.32).transform(open.value);
      final spring = Curves.easeOutBack.transform(t);
      return Opacity(
        opacity: Curves.easeOut.transform(t),
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - spring)),
          child: Transform.scale(scale: 0.8 + 0.2 * spring, child: child),
        ),
      );
    },
  );
}

/// 始めるボタンの中の場所から、板の左端へ、硬貨のように転がる円盤。
class _RollingDisc extends StatelessWidget {
  const _RollingDisc({
    required this.open,
    required this.travel,
    required this.child,
  });

  final Animation<double> open;

  /// 転がり始める場所（落ち着く場所からの隔たり）。
  final Offset travel;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: open,
    child: child,
    builder: (context, child) {
      final left =
          1 -
          const Interval(
            0.04,
            0.66,
            curve: Curves.easeInOutCubic,
          ).transform(open.value);
      return Transform.translate(
        offset: travel * left,
        child: Transform.rotate(angle: 2 * math.pi * left, child: child),
      );
    },
  );
}

/// 円盤のあった所から広がって消える、金の波紋。
class _RipplePainter extends CustomPainter {
  _RipplePainter({required this.open, required this.center})
    : super(repaint: open);

  final Animation<double> open;
  final Offset center;

  @override
  void paint(Canvas canvas, Size size) {
    // 2つの輪を、少しずらして広げる
    for (final (from, strength) in const [(0.0, 0.34), (0.16, 0.22)]) {
      final t = Interval(from, from + 0.7).transform(open.value);
      if (t == 0 || t == 1) continue;
      canvas.drawCircle(
        center,
        _discSize / 2 + size.width * 0.8 * Curves.easeOut.transform(t),
        Paint()
          ..color = NoveltyStage.accent.withValues(alpha: strength * (1 - t))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 + 22 * t,
      );
    }
  }

  @override
  bool shouldRepaint(_RipplePainter oldDelegate) =>
      open != oldDelegate.open || center != oldDelegate.center;
}

/// 今読んでいる文（いつも1行ぶんの高さを取る。全文は本文の色で分かる）。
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
            maxLines: 1,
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
