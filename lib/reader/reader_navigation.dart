/// 読書画面の位置の取得と移動をまとめる（フォークで追加）。
///
/// 縦書き/横書き・スクロール/ページめくりの4通りの表示で、
/// 「全体のどこにいるか（0〜1）」と「そこへ飛ぶ」を同じ API で扱う。
library;

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:novelty/reader/body_geometry.dart';
import 'package:novelty/reader/page_turn.dart';
import 'package:novelty/reader/reader_text_locator.dart';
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
    pageController.addListener(_syncPage);
    horizontalController.addListener(_onHorizontalScroll);
  }

  /// 縦書きページ送り用。
  final PageController pageController = PageController();

  /// 縦書きスクロール用。
  final TategakiTextController tategakiController = TategakiTextController();

  /// 横書き用。
  final ScrollController horizontalController = ScrollController();

  /// 画面の上の場所から、そこにある文字の本文位置を求める窓口。
  ///
  /// 求め方は、本文を描く部品が表示の形に合わせて登録する
  /// （本文をたたいて読み上げを移すときに使う）。
  final ReaderTextLocator textLocator = ReaderTextLocator();

  /// 今のページ（0始まり。ページ送りのときだけ使う）。
  final ValueNotifier<int> currentPage = ValueNotifier(0);

  /// 総ページ数（ページ送りのときだけ使う。分割前は 0）。
  final ValueNotifier<int> pageCount = ValueNotifier(0);

  /// 読み進めた割合（0.0〜1.0。スクロール表示のときに使う）。
  final ValueNotifier<double> progress = ValueNotifier(0);

  /// 縦書き要素の総数（縦書きスクロールの割合の計算に使う）。
  int tategakiElementCount = 0;

  // ページ送りで、自分で始めた移動の覚え書き。
  // 中身の決まりは page_turn.dart にあり、書き換えるのは _turnPage だけ
  PageTurnState _pageTurn = const PageTurnState();
  bool _isDisposed = false;

  // ページ送りの覚え書きに出来事を伝え、始める移動があれば始める。
  // 移動を始めたら true を返す
  bool _turnPage(PageTurnEvent event) {
    final step = reducePageTurn(_pageTurn, event);
    _pageTurn = step.state;
    final target = step.animateTo;
    if (target == null) return false;

    final serial = step.state.serial;
    unawaited(
      pageController
          .animateToPage(
            target,
            duration: ReaderMotion.pageTurn,
            curve: ReaderMotion.curve,
          )
          .whenComplete(() {
            if (_isDisposed) return;
            _syncPage();
            _turnPage(PageTurnEnded(serial: serial));
          }),
    );
    return true;
  }

  // ページ送りの今の位置を、表示と覚え書きに伝える。
  //
  // 本文の部品がまだ（もう）無くて位置が分からなければ、何もしない。
  // その間は、覚え書きが最後に伝えられた位置で判断する
  // （位置の代わりの値を、ここで作らない）
  void _syncPage() {
    final page = pageController.hasClients ? pageController.page : null;
    if (page == null) return;
    currentPage.value = page.round();
    _turnPage(PageMoved(page));
  }

  void _onHorizontalScroll() {
    if (!horizontalController.hasClients) return;
    final position = horizontalController.position;
    // 動ける範囲が無い（1画面に収まる）本文は、読み終わりとして扱う
    progress.value =
        scrollFraction(
          pixels: position.pixels,
          max: position.maxScrollExtent,
        ) ??
        1;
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
  /// （行き先の決め方は [reducePageTurn]）。
  bool move(
    int direction, {
    required bool isVertical,
    required bool isPageFlip,
  }) {
    if (isVertical && isPageFlip) {
      if (!pageController.hasClients) return false;
      // 組み直された直後は、位置が変わっていても知らせが来ていない
      _syncPage();
      return _turnPage(
        PageTurnRequested(direction: direction, pageCount: pageCount.value),
      );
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
