/// 本棚の画面を開いて最初に出る「Web小説」タブ（フォークで追加）。
///
/// 上に「続きを読む」、その下に今週の人気作を並べる。初めて開いた人には
/// 人気作だけが並ぶので、何も無い画面にはならない。
library;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/sites/adult_sites.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/continue_reading.dart';
import 'package:novelty/widgets/popular_novels.dart';
import 'package:novelty/widgets/source_chips.dart';

/// 「Web小説」タブの中身。
class WebHomeView extends ConsumerStatefulWidget {
  /// コンストラクタ。
  const WebHomeView({super.key});

  @override
  ConsumerState<WebHomeView> createState() => _WebHomeViewState();
}

class _WebHomeViewState extends ConsumerState<WebHomeView>
    with AutomaticKeepAliveClientMixin {
  // どのサイトの人気作を見るか（本棚の絞り込みとは別に覚える）
  NovelSource _source = NovelSource.narou;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final offline = ref.watch(isOfflineModeProvider);
    final sources = ref.watch(visibleSourcesProvider);
    final source = sources.contains(_source) ? _source : NovelSource.narou;
    final history = ref.watch(groupedHistoryProvider).value ?? [];
    final reading = continueReadingItems(
      history.expand((group) => group.items),
    );
    final owned = ref.watch(libraryNovelsProvider).value ?? [];
    // もう持っている本・読んでいる本は、人気作にもう一度は出さない
    final known = <(NovelSource, String)>{
      for (final novel in owned.cast<Novel>())
        (novel.source, novel.workId),
      for (final item in reading) (item.source, item.workId),
    };

    return ListView(
      children: [
        if (reading.isNotEmpty) ContinueReading(items: reading),
        if (offline)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'オフラインモードのため、人気作は表示していません',
              textAlign: TextAlign.center,
            ),
          )
        else ...[
          if (sources.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: SourceChips(
                sources: sources,
                selected: source,
                onChanged: (picked) => setState(() => _source = picked!),
              ),
            ),
          PopularNovels(source: source, known: known),
        ],
      ],
    );
  }
}
