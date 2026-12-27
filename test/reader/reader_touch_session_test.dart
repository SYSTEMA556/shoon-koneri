import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_touch.dart';
import 'package:novelty/reader/reader_touch_session.dart';

/// 指の受け口の状態が、出来事ごとにどう変わり、何を頼むかを確かめる。
void main() {
  const rules = ReaderTouchRules(tapSlop: 8);
  const origin = Offset(200, 300);
  const arm = ArmLongPress(Duration(milliseconds: 500));
  const disarm = DisarmLongPress();

  TouchPressed press({int pointer = 1, Offset at = origin, int ms = 0}) =>
      TouchPressed(
        pointer: pointer,
        position: at,
        globalPosition: at,
        time: Duration(milliseconds: ms),
      );

  TouchMoved move(Offset to, {int pointer = 1}) =>
      TouchMoved(pointer: pointer, globalPosition: to);

  TouchLifted lift({int pointer = 1, Offset at = origin, int ms = 100}) =>
      TouchLifted(
        pointer: pointer,
        position: at,
        globalPosition: at,
        time: Duration(milliseconds: ms),
      );

  /// [events] を順に起こし、最後の状態と、頼まれたことを順に並べて返す。
  ({TouchSession session, List<TouchEffect> effects}) run(
    List<TouchEvent> events, {
    TouchSession from = const TouchSession(),
    bool canPin = true,
    bool doubleTap = false,
  }) {
    var session = from;
    final effects = <TouchEffect>[];
    for (final event in events) {
      final step = reduceTouch(
        session,
        event,
        rules: rules,
        canPin: canPin,
        doubleTap: doubleTap,
      );
      session = step.session;
      effects.addAll(step.effects);
    }
    return (session: session, effects: effects);
  }

  /// 頼まれたことのうち、渡された指の記録だけを取り出す。
  List<TouchTrace> reported(List<TouchEffect> effects) => [
    for (final effect in effects)
      if (effect is ReportTouch) effect.trace,
  ];

  group('誰にも受け取られなかった指', () {
    test('離れてから勝ちが決まると、記録を渡す', () {
      final result = run([press(), lift(), const ArenaWon(1)]);

      expect(result.effects.take(4), [
        arm,
        const StopTracking(1),
        const ResolveArena(1, accepted: true),
        disarm,
      ]);
      final trace = reported(result.effects).single;
      expect(trace.down, origin);
      expect(trace.up, origin);
      expect(trace.travel, 0);
      expect(trace.held, const Duration(milliseconds: 100));
      expect(trace.contentWasMoving, isFalse);
      expect(result.session.touch, isNull);
    });

    test('先に勝ちが決まっていても、離れるまでは渡さない', () {
      final waiting = run([press(), const ArenaWon(1)]);
      expect(waiting.effects, [arm]);
      expect(waiting.session.touch, isNotNull);

      final result = run([lift()], from: waiting.session);
      expect(result.effects.take(3), [
        const StopTracking(1),
        const ResolveArena(1, accepted: true),
        disarm,
      ]);
      expect(reported(result.effects), hasLength(1));
      expect(result.session.touch, isNull);
    });

    test('離れただけでは、勝ちが決まるまで待つ', () {
      final result = run([press(), lift()]);

      expect(result.effects, [arm, const StopTracking(1)]);
      expect(result.session.touch, isNotNull);
    });

    test('最も離れたときの距離を覚える（戻ってきても減らない）', () {
      final result = run([
        press(),
        move(origin + const Offset(30, 0)),
        move(origin + const Offset(5, 0)),
        lift(),
        const ArenaWon(1),
      ]);

      final trace = reported(result.effects).single;
      expect(trace.travel, 30);
      expect(trace.delta, Offset.zero);
    });

    test('離した場所も、距離に数える', () {
      final result = run([
        press(),
        lift(at: origin + const Offset(0, 40)),
        const ArenaWon(1),
      ]);

      final trace = reported(result.effects).single;
      expect(trace.travel, 40);
      expect(trace.delta, const Offset(0, 40));
    });
  });

  group('ほかに受け取られた・取り消された指', () {
    test('ほかの部品が受け取ったら、記録は渡さずに片付ける', () {
      final result = run([
        press(),
        move(origin + const Offset(0, 20)),
        const ArenaLost(1),
      ]);

      expect(result.effects, [
        arm,
        const StopTracking(1),
        const ResolveArena(1, accepted: false),
        disarm,
      ]);
      expect(result.session.touch, isNull);
    });

    test('離れたあとで負けたら（子のボタンが受け取った）、片付けるだけ', () {
      final result = run([press(), lift(), const ArenaLost(1)]);

      expect(result.effects, [
        arm,
        const StopTracking(1),
        const ResolveArena(1, accepted: false),
        disarm,
      ]);
      expect(result.session.touch, isNull);
    });

    test('システムに奪われた指は、片付ける', () {
      final result = run([press(), const TouchInterrupted(pointer: 1)]);

      expect(result.effects, [
        arm,
        const StopTracking(1),
        const ResolveArena(1, accepted: false),
        disarm,
      ]);
      expect(result.session.touch, isNull);
    });

    test('2本目の指が触れたら、勝ったあとでも取り消す', () {
      final result = run([
        press(),
        const ArenaWon(1),
        const ExtraTouchPressed(),
        lift(),
      ]);

      expect(result.effects, [
        arm,
        const StopTracking(1),
        const ResolveArena(1, accepted: false),
        disarm,
      ]);
      expect(result.session.touch, isNull);
    });

    test('2本目の指は、追っている指がどれでも取り消す', () {
      final result = run([press(pointer: 7), const ExtraTouchPressed()]);

      expect(result.effects, [
        arm,
        const StopTracking(7),
        const ResolveArena(7, accepted: false),
        disarm,
      ]);
      expect(result.session.touch, isNull);
    });

    test('追っていない指の出来事は、何も変えない', () {
      final tracking = run([press()]).session;

      for (final event in <TouchEvent>[
        move(origin + const Offset(50, 0), pointer: 2),
        lift(pointer: 2),
        const ArenaWon(2),
        const ArenaLost(2),
        const TouchInterrupted(pointer: 2),
        press(pointer: 2),
      ]) {
        final step = reduceTouch(tracking, event, rules: rules, canPin: true);
        expect(step.session, same(tracking), reason: '$event');
        expect(step.effects, isEmpty, reason: '$event');
      }
    });

    test('何も追っていなければ、取り消しも勝ち負けも何も変えない', () {
      const idle = TouchSession();

      for (final event in <TouchEvent>[
        const ExtraTouchPressed(),
        const TouchInterrupted(pointer: 1),
        const ArenaWon(1),
        const ArenaLost(1),
        move(origin + const Offset(50, 0)),
        lift(),
        const LongPressElapsed(),
      ]) {
        final step = reduceTouch(idle, event, rules: rules, canPin: true);
        expect(step.session, same(idle), reason: '$event');
        expect(step.effects, isEmpty, reason: '$event');
      }
    });
  });

  group('長押しの合図', () {
    test('動かさずに待てば、合図を頼む', () {
      final result = run([press(), const LongPressElapsed()]);

      expect(result.effects, [arm, const SignalLongPress()]);
    });

    test('しきい値までの動きは、動かしていない扱い', () {
      final result = run([
        press(),
        move(origin + const Offset(8, 0)),
        const LongPressElapsed(),
      ]);

      expect(result.effects, contains(const SignalLongPress()));
    });

    test('しきい値を超えて動かしていたら、合図は頼まない', () {
      final result = run([
        press(),
        move(origin + const Offset(9, 0)),
        const LongPressElapsed(),
      ]);

      expect(result.effects, [arm]);
    });

    test('指が離れたあとなら、合図は頼まない', () {
      final result = run([press(), lift(), const LongPressElapsed()]);

      expect(result.effects, isNot(contains(const SignalLongPress())));
    });

    test('しおりを使えない画面では、待ちを始めない', () {
      final result = run([press()], canPin: false);

      expect(result.effects, isEmpty);
    });
  });

  group('動いている本文', () {
    const list = 'list';
    const pages = 'pages';

    test('指で流している最中に触れた指は、本文が動いていた扱い', () {
      final result = run([
        const ScrollBegan(list, byUser: true),
        press(),
        lift(),
        const ArenaWon(1),
      ]);

      // 止めるためのタッチなので、長押しの待ちも始めない
      expect(result.effects, isNot(contains(arm)));
      expect(reported(result.effects).single.contentWasMoving, isTrue);
    });

    test('自分で動かしている最中（ページ送りなど）は、数えない', () {
      final result = run([
        const ScrollBegan(pages, byUser: false),
        press(),
        lift(),
        const ArenaWon(1),
      ]);

      expect(result.effects.first, arm);
      expect(reported(result.effects).single.contentWasMoving, isFalse);
    });

    test('止まった直後（同じ処理の中）に触れた指も、動いていた扱い', () {
      final stopped = run([
        const ScrollBegan(list, byUser: true),
        const ScrollStopped(list),
      ]);
      expect(stopped.effects, [const SettleAfterDispatch()]);
      expect(stopped.session.isContentMoving, isTrue);

      final result = run([
        press(),
        lift(),
        const ArenaWon(1),
      ], from: stopped.session);
      expect(reported(result.effects).single.contentWasMoving, isTrue);
    });

    test('処理が終わったら、止まった直後の扱いをやめる', () {
      final result = run([
        const ScrollBegan(list, byUser: true),
        const ScrollStopped(list),
        const DispatchSettled(),
        press(),
        lift(),
        const ArenaWon(1),
      ]);

      expect(result.session.isContentMoving, isFalse);
      expect(reported(result.effects).single.contentWasMoving, isFalse);
    });

    test('触れたあとで本文が動き始めても、触れたときの扱いは変わらない', () {
      final result = run([
        press(),
        const ScrollBegan(list, byUser: true),
        lift(),
        const ArenaWon(1),
      ]);

      expect(reported(result.effects).single.contentWasMoving, isFalse);
    });

    test('入れ子の片方が止まっても、もう片方が動いていれば動いている', () {
      final result = run([
        const ScrollBegan(list, byUser: true),
        const ScrollBegan(pages, byUser: true),
        const ScrollStopped(list),
        const DispatchSettled(),
      ]);

      expect(result.session.isContentMoving, isTrue);
      expect(result.session.scrolling, {pages});
    });

    test('指で流したのではないスクロールが止まっても、何も変えない', () {
      const idle = TouchSession();

      final step = reduceTouch(
        idle,
        const ScrollStopped(pages),
        rules: rules,
        canPin: true,
      );

      expect(step.session, same(idle));
      expect(step.effects, isEmpty);
    });

    test('画面から外れた部品は、動いている扱いから外す', () {
      final result = run([
        const ScrollBegan(list, byUser: true),
        const ScrollBegan(pages, byUser: true),
        const ScrollSourcesGone({list}),
      ]);

      expect(result.session.scrolling, {pages});
      // 止まったわけではないので、止まった直後の扱いにはしない
      expect(result.effects, isEmpty);

      final empty = run([
        const ScrollSourcesGone({pages}),
      ], from: result.session);
      expect(empty.session.isContentMoving, isFalse);
    });
  });

  group('続けて触れる', () {
    test('片付いたあとの次の指は、あらためて追う', () {
      final result = run([
        press(),
        const ArenaLost(1),
        press(pointer: 2, ms: 1000),
        lift(pointer: 2, ms: 1050),
        const ArenaWon(2),
      ]);

      final trace = reported(result.effects).single;
      expect(trace.held, const Duration(milliseconds: 50));
      expect(result.session.touch, isNull);
    });
  });

  group('ダブルタップ', () {
    const near = Offset(240, 300);
    const far = Offset(200, 450);
    const armWait = ArmDoubleTap(Duration(milliseconds: 300));

    /// [at] を [ms] に触れ、[held] ミリ秒後に離す、誰にも受け取られないタップ。
    List<TouchEvent> tap({
      int pointer = 1,
      Offset at = origin,
      int ms = 0,
      int held = 50,
    }) => [
      press(pointer: pointer, at: at, ms: ms),
      lift(pointer: pointer, at: at, ms: ms + held),
      ArenaWon(pointer),
    ];

    /// 頼まれたことのうち、ダブルタップとして渡された記録だけを取り出す。
    List<TouchTrace> doubleTaps(List<TouchEffect> effects) => [
      for (final effect in effects)
        if (effect is ReportDoubleTap) effect.trace,
    ];

    test('見分けないときは、タップをすぐ渡す（待ちを始めない）', () {
      final result = run(tap());

      expect(reported(result.effects), hasLength(1));
      expect(result.effects.whereType<ArmDoubleTap>(), isEmpty);
      expect(result.session.awaitedTap, isNull);
    });

    test('タップが済んだら、渡さずに覚えて、2回目の待ちを始める', () {
      final result = run(tap(), doubleTap: true);

      expect(reported(result.effects), isEmpty);
      expect(result.effects.last, armWait);
      expect(result.session.awaitedTap?.down, origin);
      expect(result.session.touch, isNull);
    });

    test('待ちの時間が過ぎたら、1回のタップとして渡す', () {
      final result = run([
        ...tap(),
        const DoubleTapWindowElapsed(),
      ], doubleTap: true);

      expect(reported(result.effects).single.down, origin);
      expect(doubleTaps(result.effects), isEmpty);
      expect(result.session.awaitedTap, isNull);
    });

    test('近くをもう1回たたくと、ダブルタップとして渡す（1回目は渡さない）', () {
      final result = run([
        ...tap(),
        ...tap(pointer: 2, at: near, ms: 200),
      ], doubleTap: true);

      expect(doubleTaps(result.effects).single.down, near);
      expect(reported(result.effects), isEmpty);
      expect(result.session.awaitedTap, isNull);
      expect(result.session.touch, isNull);
    });

    test('2本目が触れたら、待ちを止めて成り行きを見る', () {
      final first = run(tap(), doubleTap: true);
      final second = run(
        [press(pointer: 2, at: near, ms: 200)],
        from: first.session,
        doubleTap: true,
      );

      expect(second.effects.first, isA<DisarmDoubleTap>());
      expect(reported(second.effects), isEmpty);
      expect(second.session.awaitedTap, isNotNull);
    });

    test('近いかどうかは、1回目を離した場所からの距離で決める', () {
      // ちょうど境目（100）までは近い
      final onEdge = run([
        ...tap(),
        ...tap(pointer: 2, at: origin + const Offset(100, 0), ms: 200),
      ], doubleTap: true);
      expect(doubleTaps(onEdge.effects), hasLength(1));

      final beyond = run([
        ...tap(),
        ...tap(pointer: 2, at: origin + const Offset(101, 0), ms: 200),
      ], doubleTap: true);
      expect(doubleTaps(beyond.effects), isEmpty);
    });

    test('離れた所に触れたら、覚えたタップを先に渡して、新しい指を追う', () {
      final first = run(tap(), doubleTap: true);
      final pressed = run(
        [press(pointer: 2, at: far, ms: 200)],
        from: first.session,
        doubleTap: true,
      );

      // 触れた時点で、1回目を渡す
      expect(pressed.effects.first, isA<DisarmDoubleTap>());
      expect(reported(pressed.effects).single.down, origin);
      expect(pressed.session.awaitedTap, isNull);
      expect(pressed.session.touch?.pointer, 2);

      // 新しい指がタップで済めば、それが次の1回目になる
      final lifted = run(
        [lift(pointer: 2, at: far, ms: 250), const ArenaWon(2)],
        from: pressed.session,
        doubleTap: true,
      );
      expect(reported(lifted.effects), isEmpty);
      expect(lifted.effects.last, armWait);
      expect(lifted.session.awaitedTap?.down, far);
    });

    test('2本目が動かす操作だったら、1回目・2本目の順に渡す', () {
      final result = run([
        ...tap(),
        press(pointer: 2, at: near, ms: 200),
        move(near + const Offset(0, -80), pointer: 2),
        lift(pointer: 2, at: near + const Offset(0, -80), ms: 300),
        const ArenaWon(2),
      ], doubleTap: true);

      final traces = reported(result.effects);
      expect(traces.map((t) => t.down), [origin, near]);
      expect(traces.last.travel, 80);
      expect(doubleTaps(result.effects), isEmpty);
      expect(result.session.awaitedTap, isNull);
    });

    test('2本目が長押しだったら、1回目・2本目の順に渡す', () {
      final result = run([
        ...tap(),
        ...tap(pointer: 2, at: near, ms: 200, held: 600),
      ], doubleTap: true);

      final traces = reported(result.effects);
      expect(traces.map((t) => t.down), [origin, near]);
      expect(traces.last.held, const Duration(milliseconds: 600));
      expect(doubleTaps(result.effects), isEmpty);
    });

    test('2本目をほかの部品が受け取ったら、1回目だけ渡す', () {
      final result = run([
        ...tap(),
        press(pointer: 2, at: near, ms: 200),
        const ArenaLost(2),
      ], doubleTap: true);

      expect(reported(result.effects).single.down, origin);
      expect(doubleTaps(result.effects), isEmpty);
      expect(result.session.awaitedTap, isNull);
      expect(result.session.touch, isNull);
    });

    test('2本目が取り消されたら、1回目だけ渡す', () {
      final result = run([
        ...tap(),
        press(pointer: 2, at: near, ms: 200),
        const TouchInterrupted(pointer: 2),
      ], doubleTap: true);

      expect(reported(result.effects).single.down, origin);
      expect(doubleTaps(result.effects), isEmpty);
      expect(result.session.awaitedTap, isNull);
    });

    test('動かす操作は、待たずに渡す', () {
      final result = run([
        press(),
        move(origin + const Offset(0, -80)),
        lift(at: origin + const Offset(0, -80)),
        const ArenaWon(1),
      ], doubleTap: true);

      expect(reported(result.effects), hasLength(1));
      expect(result.effects.whereType<ArmDoubleTap>(), isEmpty);
      expect(result.session.awaitedTap, isNull);
    });

    test('長押しは、待たずに渡す', () {
      final result = run(tap(held: 600), doubleTap: true);

      expect(reported(result.effects), hasLength(1));
      expect(result.effects.whereType<ArmDoubleTap>(), isEmpty);
    });

    test('しおりを使えない画面では、長く押してもタップなので、待つ', () {
      final result = run(tap(held: 600), canPin: false, doubleTap: true);

      expect(reported(result.effects), isEmpty);
      expect(result.effects.last, armWait);
    });

    test('流れている本文を止めるためのタッチは、待たずに渡す', () {
      final source = Object();
      final result = run([
        ScrollBegan(source, byUser: true),
        ...tap(),
      ], doubleTap: true);

      expect(reported(result.effects).single.contentWasMoving, isTrue);
      expect(result.effects.whereType<ArmDoubleTap>(), isEmpty);
    });

    test('2本目が触れている間の時間切れの知らせは、何も変えない', () {
      final pressed = run([
        ...tap(),
        press(pointer: 2, at: near, ms: 200),
      ], doubleTap: true);
      final elapsed = run(
        [const DoubleTapWindowElapsed()],
        from: pressed.session,
        doubleTap: true,
      );

      expect(elapsed.effects, isEmpty);
      expect(elapsed.session, same(pressed.session));
    });

    test('待っていないときの時間切れの知らせは、何も変えない', () {
      final result = run([const DoubleTapWindowElapsed()], doubleTap: true);

      expect(result.effects, isEmpty);
      expect(result.session, same(const TouchSession()));
    });

    test('待ちの間に見分けをやめても、時間が過ぎれば覚えたタップを渡す', () {
      final first = run(tap(), doubleTap: true);
      final elapsed = run(
        [const DoubleTapWindowElapsed()],
        from: first.session,
      );

      expect(reported(elapsed.effects).single.down, origin);
      expect(elapsed.session.awaitedTap, isNull);
    });

    test('待ちの間に見分けをやめたら、次のタップは別々の1回として渡す', () {
      final first = run(tap(), doubleTap: true);
      final second = run(
        tap(pointer: 2, at: near, ms: 200),
        from: first.session,
      );

      expect(reported(second.effects).map((t) => t.down), [origin, near]);
      expect(doubleTaps(second.effects), isEmpty);
      expect(second.session.awaitedTap, isNull);
    });

    test('ダブルタップのあとのタップは、あらためて1回目になる', () {
      final result = run([
        ...tap(),
        ...tap(pointer: 2, at: near, ms: 200),
        ...tap(pointer: 3, at: near, ms: 400),
      ], doubleTap: true);

      expect(doubleTaps(result.effects), hasLength(1));
      expect(reported(result.effects), isEmpty);
      expect(result.session.awaitedTap?.down, near);
      expect(result.effects.last, armWait);
    });

    test('動いている本文の覚えは、待ちの前後で変わらない', () {
      final source = Object();
      final result = run([
        ...tap(),
        ScrollBegan(source, byUser: true),
      ], doubleTap: true);

      expect(result.session.awaitedTap, isNotNull);
      expect(result.session.isContentMoving, isTrue);
    });
  });
}
