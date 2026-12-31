/// 「続きを読む」（フォークで追加）。
///
/// 読みかけの Web小説を、新しく読んだ順に少しだけ並べる。押すと、
/// 最後に開いた話の続きから始まる。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 「続きを読む」に並べる履歴を選ぶ（新しく読んだ順に、[count] 作まで）。
///
/// アプリを開いてすぐの画面に出るので、成人向けは設定にかかわらず出さない。
List<HistoryData> continueReadingItems(
  Iterable<HistoryData> history, {
  int count = 3,
}) => ([
  for (final item in history)
    if (!item.source.isAdult && (item.lastEpisode ?? 0) > 0) item,
]..sort((a, b) => b.viewedAt.compareTo(a.viewedAt))).take(count).toList();

/// 読みかけの作品を並べる。
class ContinueReading extends StatelessWidget {
  /// コンストラクタ。
  const ContinueReading({required this.items, this.onOpen, super.key});

  /// 並べる作品。
  final List<HistoryData> items;

  /// 押したとき（渡さなければ、最後に開いた話を開く）。
  final ValueChanged<HistoryData>? onOpen;

  void _open(BuildContext context, HistoryData item) {
    // 目次も積んでおき、本文から戻ると目次に出るようにする
    unawaited(
      NovelDetailRoute(
        source: item.source.name,
        workId: item.workId,
      ).push<void>(context),
    );
    unawaited(
      NovelEpisodeRoute(
        source: item.source.name,
        workId: item.workId,
        episode: item.lastEpisode!,
      ).push<void>(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(
            '続きを読む',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final item in items)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
              title: Text(
                item.title ?? '題名なし',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(
                [
                  '第${item.lastEpisode}話から',
                  if (item.writer case final writer? when writer.isNotEmpty)
                    writer,
                ].join('　'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(
                Icons.menu_book_outlined,
                color: theme.colorScheme.primary,
              ),
              onTap: () => (onOpen ?? (i) => _open(context, i))(item),
            ),
          ),
        const SizedBox(height: NoveltySpace.s),
      ],
    );
  }
}
