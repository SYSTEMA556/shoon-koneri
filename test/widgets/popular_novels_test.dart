import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/widgets/popular_novels.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Size size, {
    Set<(NovelSource, String)> known = const {},
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              PopularNovelsView(
                source: NovelSource.narou,
                known: known,
                novels: [
                  for (var i = 0; i < 14; i++)
                    NovelInfo(
                      ncode: 'n$i',
                      title: '作品$i',
                      novelType: i.isEven ? 1 : 2,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('連載と短編を、順位の順に5つずつ左右に並べる', (tester) async {
    await show(tester, const Size(1280, 1600));
    expect(find.text('小説家になろうの週間ランキングから'), findsOneWidget);
    expect(find.text('作品8'), findsOneWidget);
    expect(find.text('作品10'), findsNothing);
    final left = tester.getTopLeft(find.text('作品0'));
    final right = tester.getTopLeft(find.text('作品1'));
    expect(left.dy, right.dy);
    expect(left.dx, lessThan(right.dx));
  });

  testWidgets('持っている作品は出さず、順位は繰り上げない', (tester) async {
    await show(
      tester,
      const Size(1280, 1600),
      known: {(NovelSource.narou, 'n0'), (NovelSource.kakuyomu, 'n2')},
    );
    expect(find.text('作品0'), findsNothing);
    expect(find.text('作品2'), findsOneWidget);
    // 連載は2位から6位まで、短編は1位から5位まで
    expect(find.text('6'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('狭い画面では、連載の下に短編を並べる', (tester) async {
    await show(tester, const Size(393, 2400));
    expect(
      tester.getTopLeft(find.text('作品1')).dy,
      greaterThan(tester.getTopLeft(find.text('作品8')).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
