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
  }) {
    var session = from;
    final effects = <TouchEffect>[];
    for (final event in events) {
      final step = reduceTouch(session, event, rules: rules, canPin: canPin);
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
}
