import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/page_turn.dart';

void main() {
  group('pageTarget（ページ送りの行き先）', () {
    test('1ページ進む・戻る', () {
      expect(pageTarget(from: 2, direction: 1, pageCount: 5), 3);
      expect(pageTarget(from: 2, direction: -1, pageCount: 5), 1);
    });

    test('端では動けない', () {
      expect(pageTarget(from: 0, direction: -1, pageCount: 5), isNull);
      expect(pageTarget(from: 4, direction: 1, pageCount: 5), isNull);
    });

    test('総ページ数がまだ分からない（0）ときは、進める', () {
      expect(pageTarget(from: 0, direction: 1, pageCount: 0), 1);
      expect(pageTarget(from: 0, direction: -1, pageCount: 0), isNull);
    });
  });

  group('pageOrigin（ページ送りの起点）', () {
    test('向かっている先を覚えていなければ、今のページ', () {
      expect(pageOrigin(page: 3), 3);
      expect(pageOrigin(page: 2.6), 3);
    });

    test('向かっている途中なら、向かっている先', () {
      // 0 → 1 へ動き始めた直後（まだ動いていない）
      expect(
        pageOrigin(
          page: 0,
          heading: const PageHeading(from: 0, to: 1, isAnimating: true),
        ),
        1,
      );
      // 途中で指に止められた（動きは止まっているが、間にいる）
      expect(
        pageOrigin(page: 0.25, heading: const PageHeading(from: 0, to: 1)),
        1,
      );
      // 戻る向きも同じ
      expect(
        pageOrigin(page: 2.8, heading: const PageHeading(from: 3, to: 2)),
        2,
      );
    });

    test('出発点に戻って止まっていれば、向かっていた先は忘れる', () {
      expect(
        pageOrigin(page: 0, heading: const PageHeading(from: 0, to: 1)),
        0,
      );
    });

    test('行き先までの間にいなければ、今のページ', () {
      expect(
        pageOrigin(page: 4, heading: const PageHeading(from: 0, to: 1)),
        4,
      );
    });
  });

  group('scrollTarget（スクロール表示の行き先）', () {
    test('画面の 9 割ぶん進む・戻る', () {
      expect(
        scrollTarget(
          pixels: 1000,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: 1,
        ),
        1450,
      );
      expect(
        scrollTarget(
          pixels: 1000,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: -1,
        ),
        550,
      );
    });

    test('端を越えない', () {
      expect(
        scrollTarget(
          pixels: 4800,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: 1,
        ),
        5000,
      );
      expect(
        scrollTarget(
          pixels: 100,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: -1,
        ),
        0,
      );
    });

    test('すでに端にいれば動けない', () {
      expect(
        scrollTarget(
          pixels: 5000,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: 1,
        ),
        isNull,
      );
      expect(
        scrollTarget(
          pixels: 0,
          viewport: 500,
          min: 0,
          max: 5000,
          direction: -1,
        ),
        isNull,
      );
    });
  });

  group('reducePageTurn（向かっている先の覚え書き）', () {
    const rest = PageTurnState();
    // 0 → 1 へ動き始めた直後（位置はまだ変わっていない）
    const turning = PageTurnState(
      serial: 1,
      heading: PageHeading(from: 0, to: 1, isAnimating: true),
    );
    // 0 → 1 の途中（0.4）で止められて、ページの間にいる
    const held = PageTurnState(
      serial: 1,
      page: 0.4,
      heading: PageHeading(from: 0, to: 1),
    );

    /// 位置が [page] に変わったと知らされたあとの覚え書き。
    PageTurnState at(PageTurnState state, double page) =>
        reducePageTurn(state, PageMoved(page)).state;

    PageTurnStep request(
      PageTurnState state,
      int direction, {
      int pageCount = 5,
    }) => reducePageTurn(
      state,
      PageTurnRequested(direction: direction, pageCount: pageCount),
    );

    PageTurnStep end(PageTurnState state, int serial) =>
        reducePageTurn(state, PageTurnEnded(serial: serial));

    test('止まっている所から送ると、移動を始めて行き先を覚える', () {
      final step = request(rest, 1);

      expect(step.animateTo, 1);
      expect(step.state, turning);
    });

    test('端では移動を始めず、覚え書きも変えない', () {
      final last = at(rest, 4);
      final forward = request(last, 1);
      expect(forward.animateTo, isNull);
      expect(forward.state, last);

      final backward = request(rest, -1);
      expect(backward.animateTo, isNull);
      expect(backward.state, rest);
    });

    test('動いている途中にもう一度送ると、行き先から数える', () {
      final step = request(at(turning, 0.4), 1);

      expect(step.animateTo, 2);
      expect(
        step.state,
        const PageTurnState(
          serial: 2,
          page: 0.4,
          heading: PageHeading(from: 0, to: 2, isAnimating: true),
        ),
      );
    });

    test('動いている途中に戻すと、元のページへ戻る', () {
      final step = request(at(turning, 0.4), -1);

      expect(step.animateTo, 0);
      expect(
        step.state,
        const PageTurnState(
          serial: 2,
          page: 0.4,
          heading: PageHeading(from: 1, to: 0, isAnimating: true),
        ),
      );
    });

    test('途中で止められてページの間にいるときも、行き先から数える', () {
      expect(request(held, 1).animateTo, 2);
    });

    test('連打しても、最後のページより先へは行かない', () {
      const toLast = PageTurnState(
        serial: 1,
        page: 3,
        heading: PageHeading(from: 3, to: 4, isAnimating: true),
      );

      final step = request(toLast, 1);

      expect(step.animateTo, isNull);
      expect(step.state, toLast);
    });

    test('別のページへ移っていたら、そこから数える', () {
      final step = request(at(turning, 3), 1);

      expect(step.animateTo, 4);
      expect(
        step.state.heading,
        const PageHeading(from: 3, to: 4, isAnimating: true),
      );
    });

    test('位置は、知らされたとおりに覚える', () {
      expect(at(rest, 2.6).page, 2.6);
      expect(at(turning, 0.5).page, 0.5);
    });

    test('行き先に着いて終わったら、行き先を忘れる', () {
      final step = end(at(turning, 1), 1);

      expect(step.state, const PageTurnState(serial: 1, page: 1));
      expect(step.animateTo, isNull);
    });

    test('途中で止められて終わったら、動いていないだけで行き先は覚えておく', () {
      expect(end(at(turning, 0.4), 1).state, held);
    });

    test('終わったあとに位置を知らされなくても、最後に知らされた位置で決まる', () {
      // 途中まで動いた所で本文の部品が外れると、終わりの知らせだけが届く。
      // ページの間にいたのだから、行き先は覚えたまま
      expect(end(at(turning, 0.4), 1).state.heading, held.heading);

      // 一度も動かないうちに終わったら、ページの上にいたのだから忘れる
      expect(end(turning, 1).state, const PageTurnState(serial: 1));
    });

    test('前の移動の終わりの知らせは、次の移動に影響しない', () {
      const second = PageTurnState(
        serial: 2,
        page: 0.4,
        heading: PageHeading(from: 0, to: 2, isAnimating: true),
      );

      expect(end(second, 1).state, second);
    });

    test('動いている間は、位置が変わっても行き先を覚えたまま', () {
      expect(at(turning, 0.5).heading, turning.heading);
      expect(at(turning, 1).heading, turning.heading);
    });

    test('止められたあと、ページの上にきちんと止まったら忘れる', () {
      expect(at(held, 0.2).heading, held.heading);
      expect(at(held, 0), const PageTurnState(serial: 1));
    });

    test('動いているかは、向かっている先から決まる', () {
      expect(rest.isAnimating, isFalse);
      expect(turning.isAnimating, isTrue);
      expect(held.isAnimating, isFalse);
    });

    test('通し番号は、忘れたあとも進み続ける', () {
      final step = request(const PageTurnState(serial: 7, page: 2), 1);

      expect(step.state.serial, 8);
    });

    test('押す・止められる・また押す、の一連', () {
      var state = rest;
      final commands = <int?>[];
      for (final event in const <PageTurnEvent>[
        PageTurnRequested(direction: 1, pageCount: 5),
        PageMoved(0.4),
        // 2回目のタップの指が触れて、動きが止まった
        PageTurnEnded(serial: 1),
        PageTurnRequested(direction: 1, pageCount: 5),
        PageMoved(1.2),
        PageMoved(2),
        PageTurnEnded(serial: 2),
      ]) {
        final step = reducePageTurn(state, event);
        state = step.state;
        commands.add(step.animateTo);
      }

      expect(commands, [1, null, null, 2, null, null, null]);
      expect(state, const PageTurnState(serial: 2, page: 2));
    });
  });
}
