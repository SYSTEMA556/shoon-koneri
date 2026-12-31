import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/widgets/continue_reading.dart';

void main() {
  HistoryData read(
    String id,
    int viewedAt, {
    int? episode = 3,
    NovelSource source = NovelSource.narou,
  }) => HistoryData(
    source: source,
    workId: id,
    title: '作品$id',
    writer: '作者',
    lastEpisode: episode,
    viewedAt: viewedAt,
    updatedAt: viewedAt,
  );

  test('新しく読んだ順に3作まで。成人向けと、まだ読んでいない作品は出さない', () {
    final items = continueReadingItems([
      read('a', 1),
      read('b', 5),
      read('c', 9, source: NovelSource.novel18),
      read('d', 8, episode: null),
      read('e', 3),
      read('f', 7),
    ]);
    expect([for (final item in items) item.workId], ['f', 'b', 'e']);
  });

  testWidgets('何話から始まるかを見せ、押すとその作品を開く', (tester) async {
    HistoryData? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContinueReading(
            items: [read('a', 1)],
            onOpen: (item) => opened = item,
          ),
        ),
      ),
    );
    expect(find.text('第3話から　作者'), findsOneWidget);
    await tester.tap(find.text('作品a'));
    expect(opened?.workId, 'a');
  });
}
