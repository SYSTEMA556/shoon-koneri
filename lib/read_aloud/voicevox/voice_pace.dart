/// 声ごとの速さの補正（フォークで追加）。
///
/// 同じ「1.0倍」でも、声のモデルによって速く聞こえたり遅く聞こえたりする。
/// 声ごとに倍率を覚えておき、声を作るときに全体の速さへ掛ける。
///
/// 倍率は、保存から計算まで double で持つ（1.0 が補正なし）。% は表示だけ。
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_catalog.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 声ごとの速さの補正。
abstract final class VoicePace {
  /// 保存先。
  static const key = 'voicevox_voice_pace';

  /// 補正なし。
  static const double none = 1;

  /// いちばん遅い補正。
  static const double min = 0.7;

  /// いちばん速い補正。
  static const double max = 1.5;

  /// つまみの目盛りの数（0.05 刻み）。
  static const int divisions = 16;

  /// 補正を変えた声の ID と倍率。変えていない声（[none]）は入らない。
  static final ValueNotifier<Map<String, double>> current = ValueNotifier(
    const {},
  );

  /// 声 [id] で、全体の速さに掛ける倍率。
  static double factorOf(String id) => current.value[id] ?? none;

  /// 小数2桁に丸め、範囲に収める（つまみの端数で別の値にならないように）。
  static double normalize(double factor) =>
      ((factor * 100.0).roundToDouble() / 100.0).clamp(min, max);

  /// 「105%」。
  static String label(double factor) =>
      '${(factor * 100.0).toStringAsFixed(0)}%';

  /// 保存してある補正を読む（起動時）。壊れていれば、補正なしで始める。
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    current.value = decode(prefs.getString(key));
  }

  /// 保存した文字 [text] を読む。
  static Map<String, double> decode(String? text) {
    if (text == null) return const {};
    try {
      final json = jsonDecode(text);
      if (json is! Map<String, dynamic>) return const {};
      return Map.unmodifiable({
        for (final MapEntry(:key, :value) in json.entries)
          if (value is num && normalize(value.toDouble()) != none)
            key: normalize(value.toDouble()),
      });
    } on FormatException {
      return const {};
    }
  }

  /// 声 [id] の倍率を [factor] にして、覚えておく。
  static Future<void> select(String id, double factor) async {
    final next = {...current.value}..remove(id);
    final value = normalize(factor);
    if (value != none) next[id] = value;
    current.value = Map.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(next));
    } on Object catch (e) {
      debugPrint('声ごとの速さを保存できませんでした: $e');
    }
  }
}

/// 声ごとの速さを合わせる欄。入っている VOICEVOX の声だけを並べる。
class VoicePaceTile extends StatelessWidget {
  /// コンストラクタ。
  const VoicePaceTile({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: VoicevoxModels.installed,
    builder: (context, installed, _) {
      final voices = [
        for (final voice in voicevoxCharacters)
          if (installed?.contains(voice.model) ?? false) voice,
      ];
      if (voices.isEmpty) return const SizedBox.shrink();
      return ExpansionTile(
        title: const Text('声ごとの速さ（VOICEVOX）'),
        subtitle: const Text('声による速さの違いをそろえます。全体の速さに掛けます'),
        children: [
          for (final voice in voices)
            _PaceSlider(voice.id, voice.name, key: ValueKey(voice.id)),
        ],
      );
    },
  );
}

class _PaceSlider extends StatefulWidget {
  const _PaceSlider(this.id, this.name, {super.key});

  final String id;
  final String name;

  @override
  State<_PaceSlider> createState() => _PaceSliderState();
}

class _PaceSliderState extends State<_PaceSlider> {
  // 指で動かしている間だけの値（離したら確定する）
  double? _preview;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: VoicePace.current,
    builder: (context, _, _) {
      final factor = _preview ?? VoicePace.factorOf(widget.id);
      final label = VoicePace.label(factor);
      return ListTile(
        title: Text('${widget.name}: $label'),
        subtitle: Slider(
          value: factor,
          min: VoicePace.min,
          max: VoicePace.max,
          divisions: VoicePace.divisions,
          label: label,
          onChanged: (value) =>
              setState(() => _preview = VoicePace.normalize(value)),
          onChangeEnd: (value) {
            setState(() => _preview = null);
            unawaited(VoicePace.select(widget.id, value));
          },
        ),
      );
    },
  );
}
