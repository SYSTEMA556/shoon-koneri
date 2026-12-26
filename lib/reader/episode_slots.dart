/// 話の番号と、話を並べる枠の対応（フォークで追加）。
///
/// Web 小説の読書画面は、話を1列に並べて送る。枠と話の対応を固定して
/// おくと、話を送っても同じ話は同じ枠に居続けるので、作り済みの本文を
/// そのまま使える。「前・今・次」の3つの枠に話を割り当て直す作りだと、
/// 話が替わるたびに枠の中身が入れ替わり、本文を最初から作り直すことになる。
library;

import 'dart:math' as math;

/// 第 [episode] 話の枠の番号（第1話が 0）。
int slotOfEpisode(int episode) => math.max(episode, 1) - 1;

/// [slot] 番目の枠にある話の番号。
int episodeAtSlot(int slot) => slot + 1;

/// 用意する枠の数。
///
/// 話の数ぶん。作品の情報が古くて、開いた話（[openedEpisode]）より話の数
/// （[totalEpisodes]）が少ないときも、開いた話の枠までは用意する。
int episodeSlotCount({
  required int totalEpisodes,
  required int openedEpisode,
}) => math.max(math.max(totalEpisodes, openedEpisode), 1);
