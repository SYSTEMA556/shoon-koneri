/// 読書画面の位置の取得と移動をまとめる（フォークで追加）。
///
/// 縦書き/横書き・スクロール/ページめくりの4通りの表示で、
/// 「全体のどこにいるか（0〜1）」と「そこへ飛ぶ」を同じ API で扱う。
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:tategaki/tategaki.dart';

/// 読書画面で、ページや話を送るときの動きの長さと緩急。
abstract final class ReaderMotion {
  /// ページ送りの表示で、1ページめくる。
  static const Duration pageTurn = Duration(milliseconds: 250);

  /// スクロールの表示で、画面1枚ぶん送る。
  static const Duration scrollStep = Duration(milliseconds: 200);

  /// 前後の話へ移る（Web小説）。
  static const Duration episodeTurn = Duration(milliseconds: 300);

  /// 動きの緩急。
  static const Curve curve = Curves.easeOut;

  /// スクロールの表示で1回に送る量（画面に対する割合）。
  ///
  /// 前の画面の終わりが少し残るようにして、どこまで読んだかを見失わなくする。
  static const double scrollStepRatio = 0.9;
}

/// ページ送りの表示で、[from] から [direction]（1: 次、-1: 前）へ
/// 1ページ動くときの行き先。端にいて動けなければ null。
///
/// [pageCount] が 0（まだページに分けていない）なら、先へは進める。
int? pageTarget({
  required int from,
  required int direction,
  required int pageCount,
}) {
  final target = from + direction;
  if (target < 0 || (pageCount > 0 && target >= pageCount)) return null;
  return target;
}

/// ページ送りの表示で、どのページから数えて動くか。
///
/// ふつうは今のページ（[page] に最も近いページ）。
/// 自分で始めた移動（[headingFrom] から [heading] へ）がまだ続いている
/// （[animating]）か、その途中で止められてページの間にいるときは、
/// 向かっていた先から数える。続けて押した回数ぶん進むようにするため。
int pageOrigin({
  required double page,
  required bool animating,
  int? headingFrom,
  int? heading,
}) {
  if (headingFrom == null || heading == null) return page.round();
  final low = math.min(headingFrom, heading);
  final high = math.max(headingFrom, heading);
  // 別の所へ移っていたら、向かっていた先は関係ない
  if (page < low || page > high) return page.round();
  final isBetween = page > low && page < high;
  return animating || isBetween ? heading : page.round();
}

/// スクロールの表示で、画面1枚ぶん（の 9 割）送るときの行き先。
///
/// 端を越えない。すでに端にいて動けなければ null。
double? scrollTarget({
  required double pixels,
  required double viewport,
  required double min,
  required double max,
  required int direction,
}) {
  final target = (pixels + viewport * ReaderMotion.scrollStepRatio * direction)
      .clamp(min, max);
  return (target - pixels).abs() < 1 ? null : target;
}

/// 読書画面の「全体のどこにいるか」の表示と、シークバーでの移動をまとめる。
///
/// 表示モードごとに位置の測り方が違うため、それぞれを吸収する。
/// - 縦書きページ送り：ページ番号（[currentPage] / [pageCount]）
/// - 縦書きスクロール：何番目の要素を読んでいるか（[progress]）
/// - 横書き：スクロール量の割合（[progress]）
class ReaderNavigation {
  /// コンストラクタ。
  ReaderNavigation() {
    pageController.addListener(_onPageScroll);
    horizontalController.addListener(_onHorizontalScroll);
  }

  /// 縦書きページ送り用。
  final PageController pageController = PageController();

  /// 縦書きスクロール用。
  final TategakiTextController tategakiController = TategakiTextController();

  /// 横書き用。
  final ScrollController horizontalController = ScrollController();

  /// 今のページ（0始まり。ページ送りのときだけ使う）。
  final ValueNotifier<int> currentPage = ValueNotifier(0);

  /// 総ページ数（ページ送りのときだけ使う。分割前は 0）。
  final ValueNotifier<int> pageCount = ValueNotifier(0);

  /// 読み進めた割合（0.0〜1.0。スクロール表示のときに使う）。
  final ValueNotifier<double> progress = ValueNotifier(0);

  /// 縦書き要素の総数（縦書きスクロールの割合の計算に使う）。
  int tategakiElementCount = 0;

  // ページ送りで、自分で始めた移動の出発点と行き先（覚えていなければ null）。
  // 移動の途中か、途中で止められてページの間にいる間だけ覚えておく
  int? _headingFrom;
  int? _heading;
  // 自分で始めた移動がまだ続いているか
  bool _isTurning = false;
  // 移動を始めるたびに進める（前の移動の終わりの知らせを見分ける）
  int _turnId = 0;
  bool _isDisposed = false;

  void _onPageScroll() {
    if (!pageController.hasClients) return;
    final page = pageController.page;
    if (page == null) return;
    currentPage.value = page.round();
    if (!_isTurning) _forgetHeadingAtRest(page);
  }

  // ページの上にきちんと止まっていたら、向かっていた先を忘れる
  void _forgetHeadingAtRest(double page) {
    if ((page - page.roundToDouble()).abs() < 1e-6) {
      _headingFrom = null;
      _heading = null;
    }
  }

  // ページ送りの表示で [target] へ動かし、向かっている先として覚える
  void _turnTo(int target, {required double from}) {
    // 出発点は、今いる所のすぐ手前のページ
    _headingFrom = target > from ? from.floor() : from.ceil();
    _heading = target;
    _isTurning = true;
    final id = ++_turnId;
    unawaited(
      pageController
          .animateToPage(
            target,
            duration: ReaderMotion.pageTurn,
            curve: ReaderMotion.curve,
          )
          .whenComplete(() {
            // 次の移動が始まっていたら、そちらに任せる
            if (_isDisposed || id != _turnId) return;
            _isTurning = false;
            if (!pageController.hasClients) return;
            final page = pageController.page;
            if (page != null) _forgetHeadingAtRest(page);
          }),
    );
  }

  void _onHorizontalScroll() {
    if (!horizontalController.hasClients) return;
    final position = horizontalController.position;
    final max = position.maxScrollExtent;
    progress.value = max <= 0 ? 1 : (position.pixels / max).clamp(0, 1);
  }

  /// 縦書きスクロールで、画面の読み始め側の要素が変わったときに呼ぶ。
  void onVisibleTategakiElement(int elementIndex) {
    final total = tategakiElementCount;
    progress.value = total <= 1
        ? 0
        : (elementIndex / (total - 1)).clamp(0, 1).toDouble();
  }

  /// 1ページ（スクロール表示では画面1枚分）進む（[direction] が 1）か戻る（-1）。
  ///
  /// 動けたら true、すでに端にいて動けなければ false を返す
  /// （Web小説では false のとき前後の話へ移る）。
  ///
  /// ページ送りの表示では、動いている途中に続けて呼ぶと、呼んだ回数ぶん動く
  /// （行き先の決め方は [pageOrigin] と [pageTarget]）。
  bool move(
    int direction, {
    required bool isVertical,
    required bool isPageFlip,
  }) {
    if (isVertical && isPageFlip) {
      if (!pageController.hasClients) return false;
      final page = pageController.page ?? currentPage.value.toDouble();
      final target = pageTarget(
        from: pageOrigin(
          page: page,
          animating: _isTurning,
          headingFrom: _headingFrom,
          heading: _heading,
        ),
        direction: direction,
        pageCount: pageCount.value,
      );
      if (target == null) return false;
      _turnTo(target, from: page);
      return true;
    }
    if (isVertical) return tategakiController.scrollByPage(direction);

    if (!horizontalController.hasClients) return false;
    final position = horizontalController.position;
    final target = scrollTarget(
      pixels: position.pixels,
      viewport: position.viewportDimension,
      min: position.minScrollExtent,
      max: position.maxScrollExtent,
      direction: direction,
    );
    if (target == null) return false;
    unawaited(
      horizontalController.animateTo(
        target,
        duration: ReaderMotion.scrollStep,
        curve: ReaderMotion.curve,
      ),
    );
    return true;
  }

  /// 今見ている位置を全体の割合（0.0〜1.0）で返す。
  double currentFraction({required bool isVertical, required bool isPageFlip}) {
    if (isVertical && isPageFlip) {
      final count = pageCount.value;
      return count > 1 ? currentPage.value / (count - 1) : 0;
    }
    return progress.value;
  }

  /// ページ [page] へ移る。
  void jumpToPage(int page) {
    if (!pageController.hasClients) return;
    pageController.jumpToPage(page);
  }

  /// 全体の [fraction]（0.0〜1.0）の位置へ移る（スクロール表示）。
  void seek(double fraction, {required bool isVertical}) {
    final f = fraction.clamp(0.0, 1.0);
    if (isVertical) {
      final total = tategakiElementCount;
      if (total == 0) return;
      tategakiController.jumpToElement((f * (total - 1)).round());
      progress.value = f;
    } else if (horizontalController.hasClients) {
      final max = horizontalController.position.maxScrollExtent;
      horizontalController.jumpTo(f * max);
    }
  }

  /// 本文の組み立てが済むのを待ってから、全体の [fraction] の位置へ移る
  /// （しおりから開いたとき。フォークで追加）。
  ///
  /// 開いた直後は、縦書きの組版やスクロールの準備ができていないため、
  /// 準備ができるまで1フレームずつ待つ（最大でおよそ5秒）。
  Future<void> seekWhenReady(
    double fraction, {
    required bool isVertical,
    required bool isPageFlip,
  }) async {
    for (var frame = 0; frame < 300; frame++) {
      await SchedulerBinding.instance.endOfFrame;
      if (isVertical && isPageFlip) {
        final count = pageCount.value;
        if (count > 1 && pageController.hasClients) {
          jumpToPage((fraction.clamp(0.0, 1.0) * (count - 1)).round());
          return;
        }
      } else if (isVertical) {
        if (tategakiElementCount > 0) {
          seek(fraction, isVertical: true);
          return;
        }
      } else if (horizontalController.hasClients &&
          horizontalController.position.maxScrollExtent > 0) {
        seek(fraction, isVertical: false);
        return;
      }
    }
  }

  /// 後始末をする。
  void dispose() {
    _isDisposed = true;
    pageController.dispose();
    tategakiController.dispose();
    horizontalController.dispose();
    currentPage.dispose();
    pageCount.dispose();
    progress.dispose();
  }
}
