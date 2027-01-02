# レビューの記録

レビューで受けた指摘と、最後にどう決めたかを残す。同じ所で何度も迷わないためのもの。

- 読むとき：レビューの指摘を直すとき。書き方に迷ったとき。
- 書くとき：指摘を直した PR に、この表の行も一緒に入れる。
- 決めるのはオーナー。AI は「案」まで書き、「決定」にはしない。
- **「直さない」と決めたものも、理由を付けて残す。** あとから AI が直してしまうのを防ぐ。
- 同じ観点の指摘を2回受けたら、`code-style.md` に決まりとして足す。
- 誤字など、次に生きない指摘は書かない。

## よく見られている所

| 観点 | 件数 | 対応する決まり |
|---|---|---|
| 数字と式 | 7 | 3 |
| 名前とまとめ場所 | 6 | 7 |
| 操作と見た目 | 5 | なし（使い心地の相談） |
| 状態と繰り返し | 4 | 2 |
| 大きさ | 3 | 4 |
| 分岐とループ | 3 | 6 |
| テスト | 3 | 9 |
| 使う人への伝え方 | 2 | 8 |
| PR と範囲 | 2 | 10 |
| 文書・配布物 | 2 | 11 |
| 部品の役目 | 1 | 1 |
| build の中 | 1 | 5 |

全39件。1つの指摘に観点が2つあるときは、主なほうで数えた。表に2回出るもの（正規表現の指摘）は、1件と数えた。

## 決まったこと

コードか運用に反映した指摘。

| 番号 | 観点 | 指摘 | 最終決定 | 理由 | 出どころ |
|---|---|---|---|---|---|
| 1 | 状態と繰り返し | タップとスワイプの管理で、同時に動く所がある | 受け口を1つにし、判定を純粋な関数に出す | 同じ操作で2つ動くのを防ぐ | [#7](https://github.com/SYSTEMA556/shoon-koneri/issues/7)・[#10](https://github.com/SYSTEMA556/shoon-koneri/pull/10) |
| 2 | 状態と繰り返し | 副作用の管理が込み入っている | 読書画面の状態を不変の値にし、更新の関数を1つにする。まず一部だけ | 状態を明示して管理する | [#11](https://github.com/SYSTEMA556/shoon-koneri/issues/11)・[#13](https://github.com/SYSTEMA556/shoon-koneri/pull/13) |
| 3 | 状態と繰り返し | `if (generation != _generation)` が何度も出てくる | 確認と失敗の受け止めを `_ask` の1か所にまとめる | 同じ確認の繰り返し | [#27](https://github.com/SYSTEMA556/shoon-koneri/pull/27) |
| 4 | 分岐とループ | `try` の範囲が長すぎる | 頼みごとを待つ所と、やり直しを決める所だけにする | 失敗しうる場所に限る | [#27](https://github.com/SYSTEMA556/shoon-koneri/pull/27) |
| 5 | 分岐とループ | 回数のループと `i` で、境界が読み取りにくい | ループをやめ「読む → だめなら作り直して一度だけ」にする | 境界を名前で分かるようにする | [#27](https://github.com/SYSTEMA556/shoon-koneri/pull/27) |
| 6 | テスト | 偽物の部品が、データの見本か失敗の再現か分からない | 回数の増減をやめ、「鳴らせないファイル」を決めておく形にする | 何の代わりかを明らかにする | [#27](https://github.com/SYSTEMA556/shoon-koneri/pull/27) |
| 7 | テスト | 見本画像に文字が出ておらず、検査になっていない | 本物の日本語フォントで描き、題名や日付まで比べる | 意味のない検査に時間をかけない | [#32](https://github.com/SYSTEMA556/shoon-koneri/pull/32) |
| 8 | 数字と式 | `int` と `double` が計算で混ざっている | 速さと補正を、保存から計算まで `double` にそろえる。`int` は目盛りの数だけ | 誤差と変換の間違いを防ぐ | [#24](https://github.com/SYSTEMA556/shoon-koneri/pull/24) |
| 9 | 操作と見た目 | 0.05刻みなら、数字を手で打てないと厳しい | 入力欄を足す。ボタンとつまみも残す | 簡単な操作は保ち、細かくも選べる | [#24](https://github.com/SYSTEMA556/shoon-koneri/pull/24) |
| 10 | 操作と見た目 | 2倍を超える速さは、ほとんど要らない | 「2倍より速くする」を入れた人にだけ出す | 多くの人には要らない | [#24](https://github.com/SYSTEMA556/shoon-koneri/pull/24) |
| 11 | 操作と見た目 | 上のバーが、意図しないタップで出る | 読んでいる間は本文だけにし、真ん中のタップでバーをまとめて出す | 余白の不整合も一緒に解消できる | [#12](https://github.com/SYSTEMA556/shoon-koneri/issues/12)・[#17](https://github.com/SYSTEMA556/shoon-koneri/issues/17)・[#20](https://github.com/SYSTEMA556/shoon-koneri/pull/20) |
| 12 | 名前とまとめ場所 | コードの名前空間も、元の Novelty と分けたい | Kotlin のパッケージ名・通知の名前・ネイティブの関数名をそろえる | 慣習の問題が重なると、管理しにくくなる | [#23](https://github.com/SYSTEMA556/shoon-koneri/pull/23) |
| 13 | PR と範囲 | 作業の枝を `main` にしたい | 既定の枝とワークフローの対象を `main` にする | 元のリポジトリへ PR を出す予定がない | [#6](https://github.com/SYSTEMA556/shoon-koneri/issues/6) |
| 14 | PR と範囲 | ビルドしていないのに、画面の書き出しだけ動く | ビルドも画面の書き出しも `main` にマージした後だけにする | 費用のわりに、最終確認にならない | [#9](https://github.com/SYSTEMA556/shoon-koneri/pull/9) |
| 15 | 文書・配布物 | 仕組みを変えたのに、AI向けの文書が古いまま | `docs/collab/README.md` を今の運用にそろえる | 文書と実際がずれる | [#9](https://github.com/SYSTEMA556/shoon-koneri/pull/9) |
| 16 | 文書・配布物 | README を直しても、配っている APK が古い | 差し替わったことを、中身まで確かめる | 直したものが使う人に届かない | [#30](https://github.com/SYSTEMA556/shoon-koneri/pull/30) |

## #42 の指摘

レビューした人の承認待ち。マージしたら、上の表へ移す。

| 番号 | 観点 | 指摘 | 直し方 | 理由 | 出どころ |
|---|---|---|---|---|---|
| 17 | 数字と式 | 始めるボタンの幅の式（`text * 4 + 40`）に名前がない | 幅を文言の長さから求め、余白と最低の幅に名前を付ける。計算は `read_aloud_bar_layout.dart` の関数に出す | 直しやすさと、端末が変わっても保てること | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108136265) |
| 18 | 数字と式 | 開く動きの位置の計算が、前より読みにくい | 部品の位置を `ReadAloudOpeningLayout` にまとめ、画面は名前で呼ぶだけにする | せめて以前と同じ程度に保つ | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108165449) |
| 19 | 部品の役目 | 非公開の部品が増えている | 始めるボタン・読み上げ中の板・寸法と位置・動きの4つのファイルに分ける。前からある「どこから読むか」の画面は別の PR | 役目の分担が保たれているか | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108172857) |
| 20 | 大きさ | ボタンの大きさが決め打ち | 寸法を狭い画面用・広い画面用の2組にし、縦と横の空きで切り替える。板の操作も広い画面で大きくする | タブレットなど、複数の大きさが前提 | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108183336) |
| 21 | build の中 | 波紋の描画が、何に基づく計算で、どの段階で動くか分からない | 輪の計算を `ReadAloudRippleRing` に分けて名前を付け、描画だけをやり直すことを説明に書く | Flutter のライフサイクル上の位置を明らかにする | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108195136) |
| 22 | 名前とまとめ場所 | 文を言葉に分ける正規表現が、画面のファイルにある | `lib/read_aloud/pronunciation/fixable_words.dart` に移す。言葉の途中の記号、英字に続く数字、第○話の数字は言葉に含める。空白では区切る | 決まりがぶつかると、追えなくなる | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108217176) |
| 23 | 大きさ | 本文の下の空きが、端末の余白と二重にならないか | 作りはそのまま。実機（ジェスチャー操作・3ボタン）で確かめる（**確認待ち**） | レビューした人も欲しかった配慮。要るのは検証 | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108257315) |
| 24 | 分岐とループ | 分岐と入れ子が深すぎる | 見えていた文字を置き直す処理を関数に出し、先に `return` で抜ける | 読みにくい | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108269136) |
| 25 | 大きさ | 高さだけで、幅が考えられていない | 「幅だけ」「幅と高さを一緒に」のテストを足す。本体は前から対応していた | 片方だけ直すと漏れる | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108275998) |
| 26 | 使う人への伝え方 | 「直す言葉（長すぎたら、ここで削れます）」の意味が伝わらない | 見出しは「直す言葉」だけにし、説明は欄の下に出す。「正しい読み」も同じ形にする | 初めて見る人に分からない | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108297850) |
| 27 | 数字と式 | 「読みを直す」画面の余白や高さの数字 | `NoveltySpace` と `primaryButtonMinHeight` を使う | 計算のつながりを明らかにする | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108308435) |
| 28 | 使う人への伝え方 | 保存できないとき、理由が出ない | ボタンはいつも押せるようにし、足りない欄に理由を出す | 黙って押せないだけになっている | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108318955) |
| 29 | 状態と繰り返し | 高さが変わったかの判定を、直前でもしている | 同じかどうかを1回だけ調べ、名前を付けて使う | 同じ論理の繰り返し | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108338275) |
| 30 | テスト | 「例外を出さない」で合否を決めている | 「閉じて開き直しても、読み上げを始められる」ことを確かめる形にする | 失敗を握りつぶす方向に引っぱられる | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108348061) |
| 31 | 名前とまとめ場所 | 引数 `button` が何の判定か分からない | `isReadAloudButtonAlwaysVisible` にする（画面の言葉「いつも見せる」に合わせる） | 真偽値は `is`・`has` で始める | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108368286) |
| 32 | 名前とまとめ場所 | `readAloudButton` にだけ `is` がない | 同じく `isReadAloudButtonAlwaysVisible`。保存のキー `read_aloud_button` は変えない | ほかの設定とそろえ、AI も読み違えないようにする | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108374036) |
| 33 | 数字と式 | 読み上げの板を出す条件と値が、前より分かりにくい | `isReadAloudDockVisible` という名前を付け、画面の組み立てから離す。本棚の読書画面も同じ | 以前と同じ程度の分かりやすさに戻す | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108385502) |
| 34 | 数字と式 | 速さを選ぶ画面の余白 `24` の根拠が分からない | `sheetPaddingAboveKeyboard` を作り、同じ式の3か所で使う | 後で直すとき、どれが仲間か分かるようにする | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108401830) |

## 決まっていないこと

決まるまで、AI が推測で進めない。

| 番号 | 観点 | 内容 | 次にすること | 出どころ |
|---|---|---|---|---|
| 35 | 名前とまとめ場所 | 「取り扱い」のように、送り仮名を挟む言葉が切れる | 続けて押すと言葉がつながる形を、別の issue で考える | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108217176) |
| 36 | 名前とまとめ場所 | Dart のパッケージ名（`package:novelty/`）が元のまま | 別の PR で変える。全ファイルに触ってよいとレビューした人の了承あり | [#23](https://github.com/SYSTEMA556/shoon-koneri/pull/23) |
| 37 | 数字と式 | 数字の直書きが、ほかにも多い | #42 で決めた名前の付け方を、ほかの画面へ広げる | [#26](https://github.com/SYSTEMA556/shoon-koneri/issues/26) |
| 38 | 操作と見た目 | 空の本棚に人気作を並べる | レビューした人は「こだわらなくても。入れてもよい」。オーナーが決める | [#43](https://github.com/SYSTEMA556/shoon-koneri/pull/43) |
| 39 | 操作と見た目 | 読み上げ中の帯は無いと困る。色や強さは調整できるとよい | 帯は残す。調整の設定を付けるかは未定 | [#35](https://github.com/SYSTEMA556/shoon-koneri/issues/35) |
| 40 | 名前とまとめ場所 | 設定の真偽値のうち、前からある10個に `is` などが付いていない | 別の PR で直す | [#42](https://github.com/SYSTEMA556/shoon-koneri/pull/42#discussion_r5108374036) |
