/// 読み上げの速さの範囲・刻み・表示（フォークで追加）。
///
/// 画面では「○倍」（1.0 が標準）、設定と音声エンジンでは 0.5 を標準とする値
/// （○倍の半分）で持つ。範囲はここだけで決め、設定・再生中の画面・朗読・
/// VOICEVOX が同じ値を使う。
library;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// いちばん遅い速さ（○倍）。
const minReadingSpeed = 0.2;

/// ふだん選べる、いちばん速い速さ（○倍）。
///
/// VOICEVOX はこれを超えると聞き取りにくくなるので、
/// 超える速さは [FastReading] を入れた人にだけ出す。
const maxUsualSpeed = 2.0;

/// [FastReading] を入れたときの、いちばん速い速さ（○倍）。
const maxReadingSpeed = 3.0;

/// つまみと ＋/− の刻み（○倍）。数字で入れるときは 0.01 まで。
const readingSpeedStep = 0.05;

/// [speed]（○倍）を 0.01 に丸め、[max] までに収める。
double roundReadingSpeed(double speed, {double max = maxReadingSpeed}) =>
    ((speed * 100).roundToDouble() / 100).clamp(minReadingSpeed, max);

/// [speed]（○倍）を [readingSpeedStep] の刻みにそろえ、[max] までに収める。
double snapReadingSpeed(double speed, {double max = maxReadingSpeed}) =>
    roundReadingSpeed(
      (speed / readingSpeedStep).round() * readingSpeedStep,
      max: max,
    );

/// 手で入れた [text] を速さとして読む。数字でなければ null。
///
/// 日本語入力のままの全角の数字や「。」も受け付ける。
double? parseReadingSpeed(String text, {double max = maxReadingSpeed}) {
  final half = text.trim().replaceAll('倍', '').replaceAllMapped(
    RegExp('[０-９．。、,]'),
    (m) {
      final code = m[0]!.codeUnitAt(0);
      final digit = code - '０'.codeUnitAt(0);
      return digit >= 0 && digit <= 9 ? '$digit' : '.';
    },
  );
  if (!RegExp(r'^(\d+\.?\d*|\.\d+)$').hasMatch(half)) return null;
  final speed = double.tryParse(half);
  return speed == null ? null : roundReadingSpeed(speed, max: max);
}

/// 音声エンジンの値 [rate]（0.5 が標準）を、範囲に収める。
double clampSpeechRate(double rate) =>
    rate.clamp(minReadingSpeed / 2, maxReadingSpeed / 2);

/// 「1.0」「1.15」。
String readingSpeedNumber(double speed) {
  final text = speed.toStringAsFixed(2);
  return text.endsWith('0') ? text.substring(0, text.length - 1) : text;
}

/// 「1.0倍」「1.15倍」。
String readingSpeedLabel(double speed) => '${readingSpeedNumber(speed)}倍';

/// 2倍より速い速さを選べるようにするか。ふだんは切っておく。
abstract final class FastReading {
  /// 保存先。
  static const key = 'reading_speed_fast';

  /// いまの設定。
  static final ValueNotifier<bool> enabled = ValueNotifier(false);

  /// いま選べる、いちばん速い速さ（○倍）。
  static double get max => enabled.value ? maxReadingSpeed : maxUsualSpeed;

  /// 保存してある設定を読む（起動時）。
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    enabled.value = prefs.getBool(key) ?? false;
  }

  /// 切り替えて、覚えておく。
  static Future<void> select({required bool value}) async {
    enabled.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } on Object catch (e) {
      debugPrint('速さの上限を保存できませんでした: $e');
    }
  }
}
