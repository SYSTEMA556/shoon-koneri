/// 読み上げの速さの範囲・刻み・表示（フォークで追加）。
///
/// 画面では「○倍」（1.0 が標準）、設定と音声エンジンでは 0.5 を標準とする値
/// （○倍の半分）で持つ。範囲はここだけで決め、設定・再生中の画面・朗読・
/// VOICEVOX が同じ値を使う。
library;

/// いちばん遅い速さ（○倍）。
const minReadingSpeed = 0.2;

/// いちばん速い速さ（○倍）。
const maxReadingSpeed = 3.0;

/// 速さの刻み（○倍）。
const readingSpeedStep = 0.05;

/// 速さの目盛りの数（スライダー用）。
final int readingSpeedDivisions =
    ((maxReadingSpeed - minReadingSpeed) / readingSpeedStep).round();

/// [speed]（○倍）を範囲に収め、刻みにそろえる。
double snapReadingSpeed(double speed) {
  final steps = (speed / readingSpeedStep).round();
  // 0.05 の足し算を重ねると端数が出るので、小数2桁に丸める
  final snapped = (steps * readingSpeedStep * 100).roundToDouble() / 100;
  return snapped.clamp(minReadingSpeed, maxReadingSpeed);
}

/// 音声エンジンの値 [rate]（0.5 が標準）を、範囲に収める。
double clampSpeechRate(double rate) =>
    rate.clamp(minReadingSpeed / 2, maxReadingSpeed / 2);

/// 「1.0倍」「1.15倍」。
String readingSpeedLabel(double speed) {
  final text = speed.toStringAsFixed(2);
  return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}倍';
}
