import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/read_aloud/pronunciation/fixable_words.dart';

void main() {
  /// 押せる言葉を [ ] で囲んで、ひと続きの文に戻す。
  String marked(String sentence) => [
    for (final part in splitFixableWords(sentence))
      part.isWord ? '[${part.text}]' : part.text,
  ].join();

  test('漢字・カタカナ・英字の続きを、押せる言葉にする', () {
    expect(marked('玉葉妃から届いた、Eメールだ。'), '[玉葉妃]から[届]いた、[E][メール]だ。');
  });

  test('言葉の途中にある記号は、言葉に含める', () {
    expect(marked('ジャン・ポールが'), '[ジャン・ポール]が');
    expect(marked('ハリー＝ポッター'), '[ハリー＝ポッター]');
    expect(marked("don't stop"), "[don't] [stop]");
    expect(marked('Wi-Fiで'), '[Wi-Fi]で');
  });

  test('英字に続く数字と、第○話の数字は、言葉に含める', () {
    expect(marked('iPhone15を'), '[iPhone15]を');
    expect(marked('第3話と第１２章'), '[第3話]と[第１２章]');
  });

  test('言葉の前後の記号と、数字だけのものは含めない', () {
    expect(marked('・ポール・'), '・[ポール]・');
    expect(marked("'Hello'"), "'[Hello]'");
    expect(marked('3月5日'), '3[月]5[日]');
    expect(marked('……'), '……');
  });

  test('空白では区切る', () {
    expect(marked('New York'), '[New] [York]');
  });
}
