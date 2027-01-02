/// 読みを直すときに、文を「押せる言葉」へ区切る決まり。
///
/// 読みの辞書（`reading_dictionary.dart`）に登録する言葉の切り出しに使う。
/// ファイル名から作者や題名を読み取る正規表現とは、別のもの。
library;

/// 文を区切った1つ。`isWord` なら押せる言葉。
typedef FixablePart = ({String text, bool isWord});

const _digits = '[0-9０-９]+';
const _kanji = '[㐀-鿿々〆ヶ]+';
const _katakana = '[ァ-ヴー]+';
const _latin = '[A-Za-zＡ-Ｚａ-ｚ][A-Za-zＡ-Ｚａ-ｚ0-9０-９]*';

/// 言葉とみなすもの。上から順に当てはめる。
final _word = RegExp(
  [
    // 第3話・第12章
    '第$_digits$_kanji',
    _kanji,
    // ジャン・ポール、ハリー＝ポッター
    '$_katakana(?:[・＝]$_katakana)*',
    // iPhone15、don't、Wi-Fi
    "$_latin(?:['’-]$_latin)*",
  ].join('|'),
);

/// 文を、押せる言葉とそれ以外に分ける。
///
/// 言葉の途中にある記号（`・` `＝` `'` `-`）と、英字に続く数字は、言葉に
/// 含める。数字だけのもの・ひらがな・言葉の前後の記号は含めない。空白では
/// 区切る（「New York」は「New」と「York」）。1語ずつ登録しておけば、
/// ほかの組み合わせでも同じ読みが使える。
List<FixablePart> splitFixableWords(String sentence) {
  final parts = <FixablePart>[];
  var end = 0;
  for (final match in _word.allMatches(sentence)) {
    if (match.start > end) {
      parts.add((text: sentence.substring(end, match.start), isWord: false));
    }
    parts.add((text: match[0]!, isWord: true));
    end = match.end;
  }
  if (end < sentence.length) {
    parts.add((text: sentence.substring(end), isWord: false));
  }
  return parts;
}
