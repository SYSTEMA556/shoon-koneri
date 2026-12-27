/// 声ごとの速さの補正（フォークで追加）。
///
/// 同じ「1.0倍」でも、声のモデルによって速く聞こえたり遅く聞こえたりする。
/// 声ごとに割合を覚えておき、声を作るときに全体の速さへ掛ける。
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

  /// いちばん遅い補正（%）。
  static const min = 70;

  /// いちばん速い補正（%）。
  static const max = 150;

  /// 刻み（%）。
  static const step = 5;

  /// 補正を変えた声の ID と割合（%）。変えていない声（100%）は入らない。
  static final ValueNotifier<Map<String, int>> current = ValueNotifier(
    const {},
  );

  /// 声 [id] の割合（%）。
  static int percentOf(String id) => current.value[id] ?? 100;

  /// 声 [id] で、全体の速さに掛ける倍率。
  static double factorOf(String id) => percentOf(id) / 100;

  /// 保存してある補正を読む（起動時）。壊れていれば、補正なしで始める。
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    current.value = decode(prefs.getString(key));
  }

  /// 保存した文字 [text] を読む。
  static Map<String, int> decode(String? text) {
    if (text == null) return const {};
    try {
      final json = jsonDecode(text);
      if (json is! Map<String, dynamic>) return const {};
      return Map.unmodifiable({
        for (final MapEntry(:key, :value) in json.entries)
          if (value is int && value != 100) key: value.clamp(min, max),
      });
    } on FormatException {
      return const {};
    }
  }

  /// 声 [id] の割合を [percent] にして、覚えておく。
  static Future<void> select(String id, int percent) async {
    final next = {...current.value}..remove(id);
    final value = percent.clamp(min, max);
    if (value != 100) next[id] = value;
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
  int? _preview;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: VoicePace.current,
    builder: (context, _, _) {
      final percent = _preview ?? VoicePace.percentOf(widget.id);
      return ListTile(
        title: Text('${widget.name}: $percent%'),
        subtitle: Slider(
          value: percent.toDouble(),
          min: VoicePace.min.toDouble(),
          max: VoicePace.max.toDouble(),
          divisions: (VoicePace.max - VoicePace.min) ~/ VoicePace.step,
          label: '$percent%',
          onChanged: (value) => setState(() => _preview = value.round()),
          onChangeEnd: (value) {
            setState(() => _preview = null);
            unawaited(VoicePace.select(widget.id, value.round()));
          },
        ),
      );
    },
  );
}
