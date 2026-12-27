/// 読む速さを選ぶ部品（フォークで追加）。
library;

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/reading_speed.dart';
import 'package:novelty/theme/novelty_design.dart';

/// すぐ選べる速さ。
const listeningSpeeds = [0.8, 1.0, 1.2, 1.5, 2.0, 2.5, 3.0];

/// 速さの部品。よく使う速さのボタンと、細かく合わせるつまみ。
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
  late double _speed = snapReadingSpeed(widget.speed);

  void _set(double speed) {
    final next = snapReadingSpeed(speed);
    if (next == _speed) return;
    setState(() => _speed = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: NoveltySpace.s,
        runSpacing: NoveltySpace.s,
        children: [
          for (final speed in listeningSpeeds)
            ChoiceChip(
              label: Text(readingSpeedLabel(speed)),
              selected: _speed == speed,
              onSelected: (_) => _set(speed),
            ),
        ],
      ),
      const SizedBox(height: NoveltySpace.m),
      Text(
        readingSpeedLabel(_speed),
        key: const ValueKey('reading-speed'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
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
            child: Slider(
              value: _speed,
              min: minReadingSpeed,
              max: maxReadingSpeed,
              divisions: readingSpeedDivisions,
              label: readingSpeedLabel(_speed),
              onChanged: (value) =>
                  setState(() => _speed = snapReadingSpeed(value)),
              onChangeEnd: (value) =>
                  widget.onChanged(snapReadingSpeed(value)),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '少し速く',
            onPressed: _speed >= maxReadingSpeed
                ? null
                : () => _set(_speed + readingSpeedStep),
          ),
        ],
      ),
    ],
  );
}
