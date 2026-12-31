/// 今週の人気作（フォークで追加）。
///
/// 開いたら何も無い、という画面を作らないためのもの。中身は「見つける」と同じ
/// サイトのランキングで、アプリが選んだおすすめではない。題名を押せば作品へ移る。
library;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/providers/ranking_provider.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/widgets/novel_list_tile.dart';

/// 今週の人気作を [source] から受け取って並べる。
class PopularNovels extends ConsumerWidget {
  /// コンストラクタ。
  const PopularNovels({
    required this.source,
    this.known = const {},
    super.key,
  });

  /// どのサイトの人気作か。
  final NovelSource source;

  /// もう持っている作品（人気作には出さない）。
  final Set<(NovelSource, String)> known;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = source.isNarouFamily ? 'w' : 'weekly';
    final ranking = ref.watch(rankingProvider(source, type));
    if (ranking.novels.isNotEmpty) {
      return PopularNovelsView(
        source: source,
        novels: ranking.novels,
        known: known,
      );
    }
    // 受け取れなくても、本を探しに行く道は残す
    final failed = ranking.error != null || !ranking.hasMore;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          if (failed)
            const Text('今週の人気作を受け取れませんでした')
          else
            const CircularProgressIndicator(),
          const SizedBox(height: 16),
          const _MoreButton(),
        ],
      ),
    );
  }
}

/// 受け取った人気作の見せ方。広い画面では、連載中と短編を左右に並べる。
class PopularNovelsView extends StatelessWidget {
  /// コンストラクタ。
  const PopularNovelsView({
    required this.source,
    required this.novels,
    this.known = const {},
    super.key,
  });

  /// どのサイトの人気作か。
  final NovelSource source;

  /// ランキングの順に並んだ作品。
  final List<NovelInfo> novels;

  /// もう持っている作品（サイトと作品 ID）。人気作には出さない。
  final Set<(NovelSource, String)> known;

  static const _shown = 5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // 順位は、持っている作品も数えたまま付ける（抜いても繰り上げない）
    List<(int, NovelInfo)> pick({required bool short}) => novels
        .where((n) => (n.novelType == 2) == short)
        .indexed
        .where((e) => !known.contains((source, e.$2.workId ?? e.$2.ncode)))
        .map((e) => (e.$1 + 1, e.$2))
        .take(_shown)
        .toList();
    final short = pick(short: true);
    final long = pick(short: false);

    Widget group(String title, List<(int, NovelInfo)> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(title, style: theme.textTheme.titleSmall),
        ),
        for (final (rank, novel) in items)
          NovelListTile(item: novel, rank: rank),
      ],
    );
    final groups = [
      if (long.isNotEmpty) group('連載', long),
      if (short.isNotEmpty) group('短編（すぐ読み終わります）', short),
    ];

    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: Text(
              '今週の人気作',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '${source.label}の週間ランキングから',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (constraints.maxWidth >= 600)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final g in groups) Expanded(child: g)],
            )
          else
            ...groups,
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: _MoreButton()),
          ),
        ],
      ),
    );
  }
}

class _MoreButton extends StatelessWidget {
  const _MoreButton();

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.explore_outlined),
    label: const Text('もっと見つける'),
    onPressed: () => const ExploreRoute().go(context),
  );
}
