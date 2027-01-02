import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/bookmarks/ui/pinned_bookmarks_sheet.dart';
import 'package:novelty/koneri_guide/koneri_guide.dart';
import 'package:novelty/koneri_secrets/koneri_loading.dart';
import 'package:novelty/models/episode.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/read_aloud/playlist/playlist_player.dart';
import 'package:novelty/read_aloud/playlist/read_aloud_playlist.dart';
import 'package:novelty/read_aloud/pronunciation/reading_dictionary.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_layout.dart';
import 'package:novelty/reader/episode_slots.dart';
import 'package:novelty/reader/reader_frame.dart';
import 'package:novelty/reader/reader_navigation.dart';
import 'package:novelty/reader/reader_position_bar.dart';
import 'package:novelty/reader/reader_system_bars.dart';
import 'package:novelty/reader/reader_touch.dart';
import 'package:novelty/reader/reader_touch_surface.dart';
import 'package:novelty/reader/web_reading_positions.dart';
import 'package:novelty/repositories/novel_repository.dart';
import 'package:novelty/screens/settings/reader_settings_page.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/request_pacer.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/gesture_shield.dart';
import 'package:novelty/widgets/novel_content.dart';
import 'package:novelty/widgets/persistent_page_storage.dart';

/// 小説のページを表示するウィジェット。
class NovelPage extends HookConsumerWidget {
  /// コンストラクタ。
  const NovelPage({
    required this.source,
    required this.workId,
    super.key,
    this.episode,
    this.revised,
    this.initialFraction,
    this.initialReadAloudOffset,
  });

  /// 提供サイト（プロバイダ）。
  final NovelSource source;

  /// サイト共通の作品ID（なろうはNコード）。
  final String workId;

  /// 表示するエピソード番号。
  final int? episode;

  /// 改稿日時（指定された場合、キャッシュ判定に使用）
  final String? revised;

  /// 開いたら、その話の中のこの位置（0.0〜1.0）へ移る（しおりから開くとき）。
  final double? initialFraction;

  /// 開いたら、その話のこの文字位置の文から読み上げる（しおりから読むとき）。
  final int? initialReadAloudOffset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final novelInfoAsync = ref.watch(
      novelInfoWithCacheProvider(source, workId),
    );
    final initialEpisode = episode ?? 1;

    // 現在のエピソード番号をローカル状態で管理
    final currentEpisode = useState(initialEpisode);

    // 話を並べる枠の位置。枠と話の対応は変わらないので、画面を開いて
    // いる間は同じものを使い続ける（話を送っても、飛び直さない）
    final pageController = usePageController(
      initialPage: slotOfEpisode(initialEpisode),
    );

    // 初回履歴追加フラグ（重複追加を防ぐ）
    final hasAddedInitialHistory = useRef(false);

    // 操作バーの表示（本文に集中できるよう、初めは隠す）。
    // 書き換えは reduceReaderChrome に任せ、ここからは操作を伝えるだけ
    final chrome = useReducer(
      reduceReaderChrome,
      initialState: ReaderChrome(
        controlsVisible:
            KoneriGuideHost.maybeOf(context)?.value == KoneriGuideStep.reader,
      ),
      initialAction: ReaderIntent.none,
    );
    // 「読み上げボタンをいつも見せる」なら、画面の下（読み上げ・位置バー・
    // 端末のナビゲーションバー）は出したままにする。状態バーは出し入れ
    // しない（出し入れで画面の大きさが変わる端末でも、本文を動かさない）。
    // 設定を読み込むまでは、決めつけずに隠しておく
    final pinsBottom =
        ref.watch(settingsProvider).value?.isReadAloudButtonAlwaysVisible ??
        false;
    // そうでなければ、読んでいる間は端末のバーを隠し、操作バーを出している
    // 間は一緒に出す
    useReaderSystemBars(
      ref,
      hidden: pinsBottom || !chrome.state.controlsVisible,
      keepsNavigation: pinsBottom,
    );

    // 話ごとの位置表示・シークバー（PageViewは前後の話を組み直すため、
    // 話の番号ごとに持ち、画面を閉じるときにまとめて片付ける）
    final navigations = useMemoized(() => <int, ReaderNavigation>{});
    useEffect(
      () => () {
        for (final navigation in navigations.values) {
          navigation.dispose();
        }
      },
      const [],
    );
    ReaderNavigation navigationFor(int ep) =>
        navigations.putIfAbsent(ep, ReaderNavigation.new);

    // 読み上げ（読み終えたら次の話へ進んで読み続ける）
    final readAloud = useState<ReadAloudController?>(null);
    final readingEpisode = useState<int?>(null);
    useListenable(readAloud.value);
    useEffect(() => () => readAloud.value?.dispose(), const []);
    final isReading = readAloud.value?.isActive ?? false;
    // 読み上げ中（一時停止中を含む）は画面を消さない
    useEffect(() {
      unawaited(setReaderWakelock(enabled: isReading));
      return null;
    }, [isReading]);
    useEffect(
      () => () => unawaited(setReaderWakelock(enabled: false)),
      const [],
    );
    final settingsValue = ref.watch(settingsProvider).value;
    useEffect(() {
      final controller = readAloud.value;
      if (controller != null) applyReadAloudSettings(controller, settingsValue);
      return null;
    }, [readAloud.value, settingsValue]);
    // 読み終えたときの処理（毎回最新の状態を見るよう ref で持つ）
    final advanceRef = useRef<VoidCallback?>(null);

    // しおりから開いたときは、本文ができるのを待ってその位置へ移る
    useEffect(() {
      final fraction = initialFraction;
      if (fraction == null) return null;
      unawaited(() async {
        final s = await ref.read(settingsProvider.future);
        await navigationFor(initialEpisode).seekWhenReady(
          fraction,
          isVertical: s.isVertical,
          isPageFlip: s.isPageFlip,
        );
      }());
      return null;
    }, const []);
    final startedFromPin = useRef(false);

    // 話の途中の位置は少し待ってまとめて保存するので、閉じるときに確定させる
    final webPositions = ref.read(webReadingPositionsProvider.notifier);
    useEffect(() => () => unawaited(webPositions.flush()), const []);

    // 最初の履歴追加（novelInfoが読み込まれたら実行）
    useEffect(() {
      if (novelInfoAsync.hasValue && !hasAddedInitialHistory.value) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _updateHistory(ref, novelInfoAsync.value!, currentEpisode.value);
          hasAddedInitialHistory.value = true;
        });
      }
      return null;
    }, [novelInfoAsync.hasValue]);

    return novelInfoAsync.when(
      data: (novelInfo) {
        final totalEpisodes = novelInfo.generalAllNo ?? 1;
        final settings = ref.watch(settingsProvider);

        // 話を並べる枠の数（枠と話の対応は episode_slots.dart で固定）
        final itemCount = episodeSlotCount(
          totalEpisodes: totalEpisodes,
          openedEpisode: initialEpisode,
        );

        // 改稿日時マップを作成
        final episodeMap = useMemoized(() {
          // エピソードリストがnullの場合は空のMapを返す
          if (novelInfo.episodes == null) {
            return <int, String?>{};
          }
          return {
            for (final e in novelInfo.episodes!)
              if (e.index != null) e.index!: e.revised,
          };
        }, [novelInfo]);

        // 現在のエピソード番号が含まれるページを計算
        final currentPage = ((currentEpisode.value - 1) ~/ 100) + 1;

        // エピソードリストを監視
        final episodeListAsync = ref.watch(
          episodeListProvider(source, workId, currentPage),
        );

        // 現在のエピソードを取得
        final currentEpisodeData = episodeListAsync.maybeWhen(
          data: (episodes) {
            return episodes.firstWhere(
              (e) => e.index == currentEpisode.value,
              orElse: () => const Episode(),
            );
          },
          orElse: () => null,
        );

        String? revisedFor(int ep) =>
            (ep == episode && revised != null) ? revised : episodeMap[ep];

        Future<List<NovelContentElement>?> loadEpisode(int ep) async {
          try {
            return await ref.read(
              novelContentProvider(
                source: source,
                workId: workId,
                episode: ep,
                revised: revisedFor(ep),
              ).future,
            );
          } on Object catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('第$ep話を読み込めませんでした: $e')),
              );
            }
            return null;
          }
        }

        // 通知・車の画面に出す「第N話 サブタイトル」
        Future<String> headingOf(int ep) async {
          Episode? episodeData;
          try {
            final episodes = await ref.read(
              episodeListProvider(source, workId, ((ep - 1) ~/ 100) + 1).future,
            );
            episodeData = episodes.where((e) => e.index == ep).firstOrNull;
          } on Object catch (_) {
            // 目次が読めなくても読み上げは続ける
          }
          return buildTitle(novelInfo, ep, episodeData);
        }

        // 第 ep 話を [startAt] の文から読み上げる
        Future<void> startReading(
          int ep,
          int Function(SpeechDocument document) startAt, {
          bool announce = false,
        }) async {
          final elements = await loadEpisode(ep);
          if (elements == null) return;
          final heading = await headingOf(ep);
          // 古い読み上げを先に止める（端末の音声合成は1つを共有するため）。
          // 再生中の画面で変えた速さは「この作品を読んでいる間」のものなので、
          // 読んでいる途中で話を替えたとき・読み終えて次の話へ進むときは引き継ぐ
          // （自分で読み上げを終えたあとは、ふだんの速さに戻す）
          final previous = readAloud.value;
          final carriedSpeed =
              previous != null && (previous.isActive || previous.finished)
              ? previous.speed
              : null;
          previous?.dispose();
          final document = SpeechDocument.fromElements(elements);
          final pacer = RequestPacer(const Duration(seconds: 1));
          final controller = ReadAloudController(
            document: document,
            onCompleted: () => advanceRef.value?.call(),
            mediaTitle: novelInfo.title ?? heading,
            dictionaryScope: ReadingDictionary.webScope(source.name, workId),
            mediaSubtitle: heading,
            // 次の話へ進んだときは、話の題を読んで知らせる
            announcement: announce ? heading : null,
            chapterAfter: (ahead) async {
              final next = ep + ahead;
              if (next > totalEpisodes || !context.mounted) return null;
              await pacer.wait();
              if (!context.mounted) return null;
              final elements = await ref
                  .read(novelRepositoryProvider)
                  .keepEpisode(
                    source,
                    workId,
                    next,
                    revised: revisedFor(next),
                  );
              return SpeechChapter(
                document: SpeechDocument.fromElements(elements),
                heading: await headingOf(next),
              );
            },
          );
          applyReadAloudSettings(controller, settingsValue);
          if (carriedSpeed != null) controller.changeSpeed(carriedSpeed);
          readAloud.value = controller;
          readingEpisode.value = ep;
          if (document.segments.isEmpty) {
            // 読む文が無い話（挿絵だけ等）は飛ばして次へ
            advanceRef.value?.call();
            return;
          }
          await controller.playFrom(startAt(document));
        }

        // 1話読み終えたら、画面も次の話へ送って続きを読む
        advanceRef.value = () {
          final ep = readingEpisode.value;
          if (ep == null) return;
          if (ep >= totalEpisodes) {
            // 最終話まで読んだ。連続再生リストに入っていれば、次の作品へ
            unawaited(() async {
              final entry = WebPlaylistEntry(source, workId);
              final keys = await ref.read(readAloudPlaylistProvider.future);
              if (nextInPlaylist(keys, entry.key) == null) return;
              await ref
                  .read(playlistPlayerProvider.notifier)
                  .continueAfter(entry);
            }());
            return;
          }
          if (currentEpisode.value == ep && pageController.hasClients) {
            unawaited(
              pageController.nextPage(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              ),
            );
          }
          unawaited(startReading(ep + 1, (_) => 0, announce: true));
        };

        // 読み上げボタン：一時停止中なら再開、それ以外は今見えている所から読む。
        // [choose] なら、どこから読むかを選んでもらう
        Future<void> onReadAloudPressed(
          AppSettings appSettings, {
          bool choose = false,
        }) async {
          final current = readAloud.value;
          if (current != null &&
              current.status == ReadAloudStatus.paused &&
              readingEpisode.value == currentEpisode.value) {
            await current.resume();
            return;
          }
          final ep = currentEpisode.value;
          final elements = await loadEpisode(ep);
          if (elements == null || !context.mounted) return;
          final document = SpeechDocument.fromElements(elements);
          if (document.segments.isEmpty) {
            showNothingToReadAloud(context);
            return;
          }
          final fraction = navigationFor(ep).currentFraction(
            isVertical: appSettings.isVertical,
            isPageFlip: appSettings.isPageFlip,
          );
          final here = document.segmentIndexAtProgress(fraction);
          if (!choose) {
            await startReading(ep, (_) => here);
            return;
          }
          final choice = await showReadAloudStartSheet(context, [
            ReadAloudStartOption(
              icon: Icons.visibility_outlined,
              title: '今見ている辺りから',
              subtitle: 'この話の${(fraction * 100).round()}%の位置',
              segmentIndex: here,
            ),
            const ReadAloudStartOption(
              icon: Icons.first_page,
              title: 'この話の最初から',
              segmentIndex: 0,
            ),
          ]);
          if (choice == null) return;
          await startReading(ep, (_) => choice);
        }

        final speaking = isReading ? readAloud.value?.currentSegment : null;

        // しおりから「ここから読み上げ」で開いたとき
        final pinOffset = initialReadAloudOffset;
        if (pinOffset != null && !startedFromPin.value) {
          startedFromPin.value = true;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => unawaited(
              startReading(initialEpisode, (d) => d.segmentIndexAt(pinOffset)),
            ),
          );
        }

        // 長押しで、今見ている所にしおりを挟む（フォークで追加）。
        // 読み上げ中の話なら、読んでいる文に挟む
        Future<void> addPinAt(int ep, AppSettings appSettings) async {
          final elements = await loadEpisode(ep);
          if (elements == null || !context.mounted) return;
          final document = SpeechDocument.fromElements(elements);
          final controller = readAloud.value;
          final index =
              controller != null &&
                  controller.isActive &&
                  readingEpisode.value == ep
              ? controller.index
              : document.segmentIndexAtProgress(
                  navigationFor(ep).currentFraction(
                    isVertical: appSettings.isVertical,
                    isPageFlip: appSettings.isPageFlip,
                  ),
                );
          await addWebPin(
            context,
            ref,
            source: source,
            workId: workId,
            title: novelInfo.title ?? '',
            episode: ep,
            document: document,
            segmentIndex: index,
          );
        }

        // しおりの一覧から選んだ場所へ移る（別の話なら、その話を開き直す）
        Future<void> onPinsPressed(AppSettings appSettings) async {
          final chosen = await showWebPinsSheet(
            context,
            source: source,
            workId: workId,
          );
          if (chosen == null || !context.mounted) return;
          final (pin, action) = chosen;
          final readFromPin = action == PinAction.readAloud;
          if (pin.episode == currentEpisode.value) {
            navigationFor(pin.episode).seek(
              pin.fraction,
              isVertical: appSettings.isVertical,
            );
            if (readFromPin) {
              await startReading(
                pin.episode,
                (d) => d.segmentIndexAt(pin.offset),
              );
            }
            return;
          }
          await Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => NovelPage(
                source: source,
                workId: workId,
                episode: pin.episode,
                initialFraction: pin.fraction,
                initialReadAloudOffset: readFromPin ? pin.offset : null,
              ),
            ),
          );
        }

        // 読み上げ中に本文を続けて2回たたいたら、たたいた文から読み上げる。
        // 文字の無い所（本文の外、空の行）なら、何もしない
        void readAloudFrom(Offset globalPosition) {
          final ep = currentEpisode.value;
          final offset = navigationFor(
            ep,
          ).textLocator.bodyOffsetAt(globalPosition);
          if (offset == null) return;
          final controller = readAloud.value;
          if (controller != null && readingEpisode.value == ep) {
            unawaited(
              controller.playFrom(controller.document.segmentIndexAt(offset)),
            );
          } else {
            // 読み上げている話とは別の話を見ている: その話に切り替えて読む
            unawaited(
              startReading(ep, (document) => document.segmentIndexAt(offset)),
            );
          }
        }

        // 本文の上の指の操作を実行する（何の操作かは reader_touch.dart が決める）
        void onReaderIntent(ReaderIntent intent, AppSettings appSettings) {
          // 表示の状態は、決まりに任せる
          chrome.dispatch(intent);
          // ページ送りとしおりは、外への働きかけ
          switch (intent) {
            case ReaderIntent.none:
            case ReaderIntent.menu:
              return;
            case ReaderIntent.pin:
              unawaited(addPinAt(currentEpisode.value, appSettings));
            case ReaderIntent.next:
            case ReaderIntent.previous:
              final direction = intent == ReaderIntent.next ? 1 : -1;
              final moved = navigationFor(currentEpisode.value).move(
                direction,
                isVertical: appSettings.isVertical,
                isPageFlip: appSettings.isPageFlip,
              );
              if (moved) return;
              // 話の最後（最初）でさらに進む（戻る）と前後の話へ
              unawaited(
                direction > 0
                    ? pageController.nextPage(
                        duration: ReaderMotion.episodeTurn,
                        curve: ReaderMotion.curve,
                      )
                    : pageController.previousPage(
                        duration: ReaderMotion.episodeTurn,
                        curve: ReaderMotion.curve,
                      ),
              );
          }
        }

        return settings.when(
          data: (settings) {
            // 始めるボタンと読み上げ中の板は、同じ場所に出す。読み上げ中
            // （一時停止中を含む）は、設定に関わらず出したままにする
            final isReadAloudDockVisible =
                isReading || settings.isReadAloudButtonAlwaysVisible;
            return ReaderFrame(
              background: settings.colorTheme.background,
              ink: settings.colorTheme.text,
              controlsVisible: chrome.state.controlsVisible,
              controls: AppBar(
                // 本文の色調と同じ色にして、境目を作らない
                backgroundColor: settings.colorTheme.background,
                foregroundColor: settings.colorTheme.text,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                title: Text(
                  buildTitle(
                    novelInfo,
                    currentEpisode.value,
                    currentEpisodeData,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  // 長押しで挟んだしおりの一覧（フォークで追加）
                  IconButton(
                    icon: const Icon(Icons.bookmarks_outlined),
                    tooltip: 'しおり',
                    onPressed: () => unawaited(onPinsPressed(settings)),
                  ),
                  KoneriGuideAnchor(
                    step: KoneriGuideStep.reader,
                    child: IconButton(
                      icon: const Icon(Icons.record_voice_over_outlined),
                      tooltip: '読み上げ',
                      onPressed: () => unawaited(
                        onReadAloudPressed(settings, choose: true),
                      ),
                    ),
                  ),
                  // 読みながら文字サイズ・色調などを変えられるようにする
                  IconButton(
                    icon: const Icon(Icons.tune),
                    tooltip: '閲覧設定',
                    onPressed: () => unawaited(
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ReaderSettingsPage(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              // 本文の上の指の操作（タップ・長押し・ページ送りの動き）は、
              // ここ1か所で受ける
              content: ReaderTouchSurface(
                isVertical: settings.isVertical,
                zones: settings.tapZoneConfig,
                guideOpacity: settings.tapZoneGuideOpacity / 100,
                onIntent: (intent) => onReaderIntent(intent, settings),
                // 読み上げ中（一時停止中を含む）だけ、続けて2回のタップを
                // 見分ける（見分ける間は、1回のタップが働くのが少し遅れる）
                onDoubleTap: isReading ? readAloudFrom : null,
                child: Stack(
                  children: [
                    ReaderContentInsets(
                      child: PageView.builder(
                        scrollDirection: settings.isVertical
                            ? Axis.vertical
                            : Axis.horizontal,
                        controller: pageController,
                        itemCount: itemCount,
                        onPageChanged: (index) {
                          // 枠の半分を越えた側の話を、今の話にする
                          final arrived = episodeAtSlot(index);
                          if (arrived == currentEpisode.value) return;
                          currentEpisode.value = arrived;
                          _updateHistory(ref, novelInfo, arrived);
                        },
                        itemBuilder: (context, index) {
                          final episodeNum = episodeAtSlot(index);

                          // 指定されたエピソードかつ改稿日時が指定されている場合は
                          // そちらを優先。それ以外はNovelInfoから取得した改稿日時を使用
                          final revisedDate =
                              (episodeNum == episode && revised != null)
                              ? revised
                              : episodeMap[episodeNum];
                          final reading = episodeNum == readingEpisode.value;

                          return RepaintBoundary(
                            // 話ごとにスクロール位置を覚えて、次に開いたとき続きから
                            child: _EpisodeBookmarkScope(
                              positionKey: webEpisodeKey(
                                source,
                                workId,
                                episodeNum,
                              ),
                              mode: readingModeKey(
                                isVertical: settings.isVertical,
                                isPageFlip: settings.isPageFlip,
                              ),
                              child: NovelContent(
                                source: source,
                                workId: workId,
                                episode: episodeNum,
                                revised: revisedDate,
                                // 話の先頭の余白に出す題（操作バーと同じもの）
                                heading: buildTitle(
                                  novelInfo,
                                  episodeNum,
                                  episodeListAsync.maybeWhen(
                                    data: (episodes) => episodes
                                        .where((e) => e.index == episodeNum)
                                        .firstOrNull,
                                    orElse: () => null,
                                  ),
                                ),
                                navigation: navigationFor(episodeNum),
                                // 読み上げ中の話にだけ、読んでいる文の色を付ける
                                highlight: reading ? speaking?.range : null,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    // 縦書きモード時、ホームジェスチャーとの競合を防ぐためシールドを表示
                    if (settings.isVertical) const GestureShield(),
                  ],
                ),
              ),
              // 今の話の中のページ（位置）とシークバー（操作バーと一緒に出す）
              positionBar: ReaderPositionBar(
                key: ValueKey(currentEpisode.value),
                navigation: navigationFor(currentEpisode.value),
                isVertical: settings.isVertical,
                isPageFlip: settings.isPageFlip,
                textColor: settings.colorTheme.text,
                controlsVisible: chrome.state.controlsVisible,
                onToggleControls: () => chrome.dispatch(ReaderIntent.menu),
              ),
              readAloudBar: isReadAloudDockVisible
                  ? ReadAloudDock(
                      controller: readAloud.value,
                      onStart: () => unawaited(onReadAloudPressed(settings)),
                      onChooseStart: () => unawaited(
                        onReadAloudPressed(settings, choose: true),
                      ),
                    )
                  : null,
              readAloudBarHeight: readAloudBandHeight(context),
              pinnedPositionBarHeight: pinsBottom
                  ? ReaderPositionBar.height
                  : null,
            );
          },
          loading: () => Scaffold(
            appBar: AppBar(),
            body: const KoneriLoading(),
          ),
          error: (e, s) => Scaffold(
            appBar: AppBar(),
            body: Center(child: Text('Error: $e')),
          ),
        );
      },
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const KoneriLoading(),
      ),
      error: (e, s) => Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('エラーが発生しました: $e'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('戻る'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _updateHistory(WidgetRef ref, NovelInfo novelInfo, int episode) {
    unawaited(
      ref
          .read(novelRepositoryProvider)
          .addToHistory(
            source: source,
            workId: workId,
            title: novelInfo.title ?? '',
            writer: novelInfo.writer ?? '',
            lastEpisode: episode,
          ),
    );
  }

  /// AppBarに表示するタイトルを生成する。
  ///
  /// - 短編の場合: 小説タイトルのみ
  /// - 連載の場合: 「第X話 サブタイトル」または「第X話」
  @visibleForTesting
  static String buildTitle(
    NovelInfo novelInfo,
    int currentEpisodeNum,
    Episode? currentEpisode,
  ) {
    // 短編の場合はタイトルのみ
    if (novelInfo.novelType == 2) {
      return novelInfo.title ?? '';
    }

    // 連載の場合
    final subtitle = currentEpisode?.subtitle;

    // サブタイトルがある場合は「第X話 サブタイトル」
    // ない場合は「第X話」のみ
    if (subtitle != null && subtitle.isNotEmpty) {
      return '第$currentEpisodeNum話 $subtitle';
    } else {
      return '第$currentEpisodeNum話';
    }
  }
}

/// 1話分の本文のスクロール位置を、話ごとに保存・復元する。
///
/// 本文ウィジェットのスクロール位置の保存先（[PageStorage]）を
/// 差し替えることで、アプリを閉じても話の途中から読めるようにする。
class _EpisodeBookmarkScope extends HookConsumerWidget {
  const _EpisodeBookmarkScope({
    required this.positionKey,
    required this.mode,
    required this.child,
  });

  final String positionKey;
  final String mode;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 保存済みの位置を読み終えたかどうか（読み込みはすぐ終わる）
    final loaded = ref.watch(
      webReadingPositionsProvider.select((value) => !value.isLoading),
    );
    final notifier = ref.read(webReadingPositionsProvider.notifier);
    final modeRef = useRef(mode)..value = mode;
    final bucket = useMemoized(
      () {
        final saved = ref.read(webReadingPositionsProvider).value;
        return PersistentPageStorageBucket(
          initialValues: {...?saved?[positionKey]?.offsets},
          currentKey: () => modeRef.value,
          // スクロール処理の途中で状態を変えないよう、処理後に反映する
          onWrite: (key, value) => scheduleMicrotask(
            () => notifier.record(positionKey, mode: key, offset: value),
          ),
        );
      },
      [positionKey, loaded],
    );
    // 読み込みが済んだら作り直して、保存済みの位置を反映させる
    return PageStorage(
      key: ValueKey(loaded),
      bucket: bucket,
      child: child,
    );
  }
}
