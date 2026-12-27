import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_native.dart';

class _Native implements VoicevoxNative {
  final started = Completer<void>();
  final pending = Completer<String?>();
  final played = <String>[];
  bool success = true;

  /// 初めに失敗させる再生の回数。
  int failures = 0;

  /// 作り直しを頼まれた回数。
  int fresh = 0;

  /// 部品が入っていることにする。
  bool available = true;

  @override
  Future<Object?> call(String method, [Map<String, Object?>? arguments]) async {
    if (method == 'status') return {'available': available};
    if (method == 'synthesize') {
      if (arguments?['fresh'] == true) fresh++;
      if (!started.isCompleted) {
        started.complete();
        return pending.future;
      }
      return 'new.wav';
    }
    if (method == 'play') {
      played.add(arguments!['path']! as String);
      if (failures > 0) {
        failures--;
        return false;
      }
      return success;
    }
    return null;
  }
}

class _Speaker implements SpeechEngine {
  final spoken = <String>[];
  Set<String> failing = const {};

  @override
  Future<void> apply(
    SpeechProsody prosody, {
    String? voice,
    SpeechDirection? direction,
  }) async {}

  @override
  Future<void> prefetch(
    String text,
    SpeechProsody prosody, {
    String? voice,
    SpeechDirection? direction,
    int ahead = 1,
  }) async {}

  @override
  Future<void> speak(String text) async {
    if (failing.contains(text)) throw StateError('読めない');
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  const prosody = SpeechProsody(rate: 0.5, pitch: 1, volume: 1);
  late _Native native;
  late VoicevoxEngine engine;
  setUp(() {
    final original = voicevoxNative;
    native = _Native();
    voicevoxNative = native;
    engine = VoicevoxEngine();
    addTearDown(() => voicevoxNative = original);
  });

  test('停止前の合成が再開後に完了しても再生しない', () async {
    await engine.apply(prosody);
    final old = engine.speak('前の文。');
    await native.started.future;
    await engine.stop();
    await engine.apply(prosody);
    await engine.speak('次の文。');
    native.pending.complete('old.wav');
    await old;
    expect(native.played, ['new.wav']);
  });

  test('再生失敗を完了として扱わない', () async {
    await engine.apply(prosody);
    native.success = false;
    native.pending.complete('error.wav');
    await expectLater(engine.speak('失敗。'), throwsStateError);
  });

  test('停止していないのに合成結果が消えたら同じ文を再試行する', () async {
    await engine.apply(prosody);
    native.pending.complete(null);
    await engine.speak('再試行。');
    expect(native.played, ['new.wav']);
  });

  test('一時的に鳴らせなくても、声を作り直して同じ文を読む', () async {
    await engine.apply(prosody);
    native
      ..failures = 1
      ..pending.complete('old.wav');
    await engine.speak('やり直し。');
    expect(native.played, ['old.wav', 'new.wav']);
    expect(native.fresh, 1);
    expect(VoicevoxEngine.lastError.value, isNull);
    expect(VoicevoxEngine.lastFailure.value?.reason, contains('再生'));
  });

  test('やり直しを待つ間に止めたら、もう鳴らさない', () async {
    await engine.apply(prosody);
    native
      ..failures = 1
      ..pending.complete('old.wav');
    final speaking = engine.speak('止める。');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await engine.stop();
    await speaking;
    expect(native.played, ['old.wav']);
  });

  group('端末の声への切り替え', () {
    late _Speaker system;
    late _Speaker voicevox;
    late CompositeSpeechEngine composite;
    setUp(() {
      system = _Speaker();
      voicevox = _Speaker();
      composite = CompositeSpeechEngine(system: system, voicevox: voicevox);
    });

    Future<void> read(String text) async {
      await composite.apply(prosody, voice: 'voicevox:metan');
      await composite.speak(text);
    }

    test('読めなかった文だけ端末の声で読み、次の文は VOICEVOX に戻す', () async {
      voicevox.failing = {'二'};
      for (final text in ['一', '二', '三']) {
        await read(text);
      }
      expect(voicevox.spoken, ['一', '三']);
      expect(system.spoken, ['二']);
    });

    test('続けて3文読めなければ、あとは端末の声で読む', () async {
      voicevox.failing = {'一', '二', '三'};
      for (final text in ['一', '二', '三', '四']) {
        await read(text);
      }
      expect(voicevox.spoken, isEmpty);
      expect(system.spoken, ['一', '二', '三', '四']);
    });

    test('途中で読めれば、失敗の数え直しになる', () async {
      voicevox.failing = {'一', '二', '四', '五'};
      for (final text in ['一', '二', '三', '四', '五', '六']) {
        await read(text);
      }
      expect(voicevox.spoken, ['三', '六']);
      expect(system.spoken, ['一', '二', '四', '五']);
    });
  });
}
