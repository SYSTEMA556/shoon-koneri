import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/voicevox/voice_pace.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final metan = voicevoxCharacterOf('voicevox:metan')!;
  final other = voicevoxCharacters.firstWhere((v) => v.id != metan.id);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VoicePace.current.value = const {};
  });
  tearDown(() {
    VoicePace.current.value = const {};
    VoicevoxModels.installed.value = null;
  });

  double speedOf(VoicevoxCharacter character, double rate) =>
      VoicevoxRequest.of(
        'こんにちは',
        SpeechProsody(rate: rate, pitch: 1, volume: 1),
        character,
        null,
      ).speed;

  test('補正は、その声の速さにだけ掛かる', () async {
    await VoicePace.select(metan.id, 1.2);
    expect(speedOf(metan, 0.5), 1.2);
    expect(speedOf(other, 0.5), 1.0);
  });

  test('2倍より速くでき、3倍で止まる', () async {
    expect(speedOf(metan, 1.25), 2.5);
    await VoicePace.select(metan.id, 1.5);
    expect(speedOf(metan, 1.5), 3.0);
  });

  test('保存して読み戻せる。100% に戻すと覚えない', () async {
    await VoicePace.select(metan.id, 0.85);
    VoicePace.current.value = const {};
    await VoicePace.load();
    expect(VoicePace.factorOf(metan.id), 0.85);

    await VoicePace.select(metan.id, 1);
    expect(VoicePace.current.value, isEmpty);
    await VoicePace.load();
    expect(VoicePace.current.value, isEmpty);
  });

  test('整数で書かれていても小数として読み、端数は丸める', () {
    expect(VoicePace.decode('{"metan":1,"a":1.1000000000000001}'), {'a': 1.1});
    expect(VoicePace.normalize(0.7 + 0.05 * 3), 0.85);
    expect(VoicePace.label(1.15), '115%');
  });

  test('壊れた保存は、補正なしとして扱う', () {
    expect(VoicePace.decode('こわれた'), isEmpty);
    expect(VoicePace.decode('[1]'), isEmpty);
    expect(VoicePace.decode('{"metan":"速い","zundamon":999}'), {
      'zundamon': VoicePace.max,
    });
  });

  testWidgets('入っている声だけを並べ、つまみで変えられる', (tester) async {
    Widget app() => const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: VoicePaceTile())),
    );
    await tester.pumpWidget(app());
    expect(find.byType(ExpansionTile), findsNothing);

    VoicevoxModels.installed.value = {metan.model!};
    await tester.pump();
    await tester.tap(find.text('声ごとの速さ（VOICEVOX）'));
    await tester.pumpAndSettle();
    expect(find.text('${metan.name}: 100%'), findsOneWidget);

    await tester.drag(find.byType(Slider).first, const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(VoicePace.factorOf(metan.id), VoicePace.max);
    final label = VoicePace.label(VoicePace.max);
    expect(find.text('${metan.name}: $label'), findsOneWidget);
  });
}
