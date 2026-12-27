/// 読む速さを選ぶ部品（フォークで追加）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/reading_speed.dart';
import 'package:novelty/theme/novelty_design.dart';

/// すぐ選べる速さ。
const listeningSpeeds = [0.8, 1.0, 1.2, 1.5, 2.0];

/// [FastReading] を入れたときに足す、すぐ選べる速さ。
const fastListeningSpeeds = [2.5, 3.0];

/// 速さの部品。よく使う速さのボタン・数字の入力欄・つまみ。
///
/// つまみを動かしている間は表示だけを変え、離したときに [onChanged] を呼ぶ
/// （動かすたびに声を作り直さないため）。
class SpeedPicker extends StatefulWidget {
  /// コンストラクタ。
  const SpeedPicker({required this.speed, required this.onChanged, super.key});

  /// 初めの速さ（○倍）。
  final double speed;

  /// 速さが決まったとき。
  final ValueChanged<double> onChanged;

  @override
  State<SpeedPicker> createState() => _SpeedPickerState();
}

class _SpeedPickerState extends State<SpeedPicker> {
  late double _speed = roundReadingSpeed(widget.speed);
  late final _input = TextEditingController(text: readingSpeedNumber(_speed));
  final _focus = FocusNode();
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(SpeedPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 設定の読み込みが終わったときなど、外から変わった速さに合わせる
    if (widget.speed != oldWidget.speed) {
      _speed = roundReadingSpeed(widget.speed);
      if (!_focus.hasFocus) _input.text = readingSpeedNumber(_speed);
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocusChanged)
      ..dispose();
    _input.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) {
      // すぐ打ち替えられるように、全部を選んでおく
      _input.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _input.text.length,
      );
    } else {
      _submit();
    }
  }

  // 入力欄の数字で決める。読めなければ、元の速さのまま知らせる
  void _submit() {
    final speed = parseReadingSpeed(_input.text, max: FastReading.max);
    if (speed == null) {
      setState(() => _invalid = true);
      return;
    }
    _set(speed);
  }

  void _set(double speed) {
    final next = roundReadingSpeed(speed, max: FastReading.max);
    final changed = next != _speed;
    setState(() {
      _speed = next;
      _invalid = false;
    });
    _input.text = readingSpeedNumber(next);
    if (changed) widget.onChanged(next);
  }

  void _setFast(bool value) {
    unawaited(FastReading.select(value: value));
    // 切ったときに2倍を超えていたら、2倍へ戻す
    if (!value && _speed > maxUsualSpeed) _set(maxUsualSpeed);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: FastReading.enabled,
    builder: (context, fast, _) => _content(context, fast: fast),
  );

  Widget _content(BuildContext context, {required bool fast}) {
    final max = FastReading.max;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: NoveltySpace.s,
          runSpacing: NoveltySpace.s,
          children: [
            for (final speed in [
              ...listeningSpeeds,
              if (fast) ...fastListeningSpeeds,
            ])
              ChoiceChip(
                label: Text(readingSpeedLabel(speed)),
                selected: _speed == speed,
                onSelected: (_) => _set(speed),
              ),
          ],
        ),
        const SizedBox(height: NoveltySpace.m),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.remove),
              tooltip: '少し遅く',
              onPressed: _speed <= minReadingSpeed
                  ? null
                  : () => _set(_speed - readingSpeedStep),
            ),
            Expanded(
              child: TextField(
                key: const ValueKey('reading-speed'),
                controller: _input,
                focusNode: _focus,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.done,
                onTapOutside: (_) => _focus.unfocus(),
                decoration: InputDecoration(
                  labelText: '速さ',
                  suffixText: '倍',
                  helperText:
                      '${readingSpeedNumber(minReadingSpeed)}〜'
                      '${readingSpeedNumber(max)}の数字',
                  errorText: _invalid ? '数字で入れてください' : null,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: '少し速く',
              onPressed: _speed >= max
                  ? null
                  : () => _set(_speed + readingSpeedStep),
            ),
          ],
        ),
        Slider(
          value: _speed.clamp(minReadingSpeed, max),
          min: minReadingSpeed,
          max: max,
          divisions: ((max - minReadingSpeed) / readingSpeedStep).round(),
          label: readingSpeedLabel(_speed),
          onChanged: (value) => setState(() {
            _speed = snapReadingSpeed(value, max: max);
            _invalid = false;
            _input.text = readingSpeedNumber(_speed);
          }),
          onChangeEnd: (value) =>
              widget.onChanged(snapReadingSpeed(value, max: max)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('2倍より速くする'),
          subtitle: Text(
            '${readingSpeedLabel(maxReadingSpeed)}まで選べます。'
            'VOICEVOX の声は聞き取りにくくなります',
          ),
          value: fast,
          onChanged: _setFast,
        ),
      ],
    );
  }
}
