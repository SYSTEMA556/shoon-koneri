/// ローカルのテキストを表示する読書画面（フォークで追加）。
///
/// 本文の描画は Web 小説と同じ NovelContentView を使う。読み上げは
/// 親（本棚の画面）から渡されたものを使い、無ければ自分で作って片付ける。
library;

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/bookmarks/ui/pinned_bookmarks_sheet.dart';
import 'package:novelty/koneri_guide/koneri_guide.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/import/epub_text.dart';
import 'package:novelty/read_aloud/pronunciation/reading_dictionary.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar_layout.dart';
import 'package:novelty/reader/reader_appearance.dart';
import 'package:novelty/reader/reader_frame.dart';
import 'package:novelty/reader/reader_navigation.dart';
import 'package:novelty/reader/reader_position_bar.dart';
import 'package:novelty/reader/reader_system_bars.dart';
import 'package:novelty/reader/reader_touch.dart';
import 'package:novelty/reader/reader_touch_surface.dart';
import 'package:novelty/screens/settings/reader_settings_page.dart';
import 'package:novelty/text/plain_text_novel_parser.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content.dart';
import 'package:novelty/widgets/persistent_page_storage.dart';

/// 端末内のテキストファイルを選択し、読書画面で開く。
///
/// キャンセル時は何もしない。読み込みに失敗した場合はSnackBarで通知する。
Future<void> openLocalTextFile(BuildContext context) async {
  final FilePickerResult? result;
  try {
    result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'epub'],
      dialogTitle: 'テキスト・EPUB を選択',
      // パスを持たないプラットフォーム（Web等）でも読めるよう内容を直接受け取る
      withData: true,
    );
  } on Object catch (e) {
    if (context.mounted) _showError(context, 'ファイルを選択できませんでした: $e');
    return;
  }

  if (result == null || result.files.isEmpty) return;
  final picked = result.files.single;
  final bytes = picked.bytes;
  if (bytes == null) {
    if (context.mounted) _showError(context, 'ファイルを読み込めませんでした');
    return;
  }

  // 本文の掃除・表記ゆれの設定は本棚と同じものを使う
  if (!context.mounted) return;
  final options = await ProviderScope.containerOf(
    context,
    listen: false,
  ).read(localTextOptionsProvider.future).catchError(
    (Object _) => const LocalTextOptions(),
  );
  final List<NovelContentElement> elements;
  try {
    // EPUB は中の本文を取り出す（ルビは「｜漢字《かんじ》」の形になる）
    final isEpub = picked.name.toLowerCase().endsWith('.epub');
    elements = PlainTextNovelParser.parse(
      isEpub ? readEpub(bytes).text : PlainTextNovelParser.decode(bytes),
      clean: options.cleanMarkup,
      unifyWidth: options.unifyWidth,
      removeOcrNoise: options.removeOcrNoise,
    );
  } on UnsupportedTextEncodingException catch (e) {
    if (context.mounted) _showError(context, e.toString());
    return;
  } on EpubFormatException catch (e) {
    if (context.mounted) _showError(context, e.toString());
    return;
  } finally {
    // FilePickerのキャッシュは自動削除されないため、読み込み後に消去する
    unawaited(
      FilePicker.platform.clearTemporaryFiles().then<void>(
        (_) {},
        onError: (Object _) {},
      ),
    );
  }

  if (!context.mounted) return;
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => LocalTextReaderPage(
        title: _stripExtension(picked.name),
        elements: elements,
      ),
    ),
  );
}

void _showError(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

String _stripExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

/// ローカルの作品を読み上げる [ReadAloudController] を作る。
///
/// 読み上げた位置は、次回「前回の続きから」読めるよう [positions] に保存する
/// （[workId] が null なら保存しない）。
ReadAloudController createLocalReadAloud({
  required SpeechDocument document,
  required String title,
  required ReadingPositionsNotifier positions,
  String? workId,
  String? author,
  String? announcement,
  VoidCallback? onCompleted,
  List<SpeechDirection>? directions,
}) {
  return ReadAloudController(
    document: document,
    directions: directions,
    mediaTitle: title,
    mediaSubtitle: author,
    dictionaryScope: workId == null
        ? null
        : ReadingDictionary.localScope(workId),
    announcement: announcement,
    onCompleted: onCompleted,
    onPositionChanged: (segment) {
      final id = workId;
      if (id == null) return;
      scheduleMicrotask(
        () => positions.record(id, ttsOffset: segment.start),
      );
    },
  );
}

/// ローカルのテキストファイルを表示する読書画面。
///
/// 縦書き／横書き・ページめくり・ルビなどの閲覧設定は
/// サイトの小説と同じものが適用される。
/// [workId] を指定すると、読書位置（しおり）を自動で保存・復元する。
class LocalTextReaderPage extends HookConsumerWidget {
  /// コンストラクタ。
  const LocalTextReaderPage({
    required this.title,
    required this.elements,
    this.workId,
    this.sharedReadAloud,
    this.initialFraction,
    this.guideSample = false,
    super.key,
  });

  /// 開いたら移る位置（全体の 0.0〜1.0。しおりから開いたとき）。
  final double? initialFraction;

  /// 案内用の見本だけは再生終了時に元の画面へ戻す。
  final bool guideSample;

  /// 画面タイトル（ファイル名）。
  final String title;

  /// 表示する本文要素。
  final List<NovelContentElement> elements;

  /// ローカルライブラリの作品ID。null の場合は読書位置を保存しない。
  final String? workId;

  /// 親が用意した読み上げ（連続再生で次の作品へ進むときに使う）。
  ///
  /// null ならこの画面で作り、閉じるときに片付ける。
  /// 親が用意したものは親が片付ける。
  final ReadAloudController? sharedReadAloud;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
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
    final pinsBottom = settings.value?.isReadAloudButtonAlwaysVisible ?? false;
    // そうでなければ、読んでいる間は端末のバーを隠し、操作バーを出している
    // 間は一緒に出す
    useReaderSystemBars(
      ref,
      hidden: pinsBottom || !chrome.state.controlsVisible,
      keepsNavigation: pinsBottom,
    );
    // 設定を読み込むまでは、既定の見た目で組む。
    // 「まだ読み込めていない」を解くのはここだけで、下では決まった値を使う
    final settingsValue = settings.value;
    final isVertical = settingsValue?.isVertical ?? false;
    final isPageFlip = settingsValue?.isPageFlip ?? false;
    final colors = settingsValue?.colorTheme ?? ReaderColorTheme.system;
    final zones = settingsValue?.tapZoneConfig;
    final guideOpacity = (settingsValue?.tapZoneGuideOpacity ?? 0) / 100;
    final mode = readingModeKey(isVertical: isVertical, isPageFlip: isPageFlip);

    void closeSample() {
      if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    }

    // 読み上げ
    final positionsNotifier = ref.read(readingPositionsProvider.notifier);
    // 親が読み上げを用意していれば、その文の分割を使う（作り直さない）
    final document = useMemoized(
      () => sharedReadAloud?.document ?? SpeechDocument.fromElements(elements),
      [elements, sharedReadAloud],
    );
    final ownReadAloud = useMemoized(
      () => sharedReadAloud == null
          ? createLocalReadAloud(
              document: document,
              title: title,
              workId: workId,
              positions: positionsNotifier,
              onCompleted: guideSample ? closeSample : null,
            )
          : null,
      [document, sharedReadAloud],
    );
    useEffect(() => ownReadAloud?.dispose, [ownReadAloud]);
    final readAloud = sharedReadAloud ?? ownReadAloud!;
    useListenable(readAloud);
    useEffect(() {
      applyReadAloudSettings(readAloud, settingsValue);
      return null;
    }, [readAloud, settingsValue]);
    final speaking = readAloud.isActive ? readAloud.currentSegment : null;

    // 読み上げ中（一時停止中を含む）は画面を消さない
    useEffect(() {
      unawaited(setReaderWakelock(enabled: readAloud.isActive));
      return null;
    }, [readAloud.isActive]);
    useEffect(
      () => () => unawaited(setReaderWakelock(enabled: false)),
      const [],
    );

    // 全体のどこにいるかの表示とシークバー
    final navigation = useMemoized(ReaderNavigation.new);
    useEffect(() => navigation.dispose, [navigation]);

    Widget body = NovelContentBody(
      workId: workId ?? 'local:$title',
      episode: 1,
      settings: settings,
      content: AsyncData(elements),
      // 話の先頭の余白に出す題（操作バーと同じもの）
      heading: title,
      highlight: speaking?.range,
      navigation: navigation,
    );

    final id = workId;
    if (id != null) {
      body = _BookmarkScope(workId: id, mode: mode, child: body);
    }

    // 読み上げ中に本文を続けて2回たたいたら、たたいた文から読み上げる。
    // 文字の無い所（本文の外、空の行）なら、何もしない
    void readAloudFrom(Offset globalPosition) {
      final offset = navigation.textLocator.bodyOffsetAt(globalPosition);
      if (offset == null) return;
      unawaited(readAloud.playFrom(document.segmentIndexAt(offset)));
    }

    // 本文の上の指の操作を実行する（何の操作かは reader_touch.dart が決める）
    void onReaderIntent(ReaderIntent intent) {
      // 表示の状態は、決まりに任せる
      chrome.dispatch(intent);
      // ページ送りとしおりは、外への働きかけ
      switch (intent) {
        case ReaderIntent.none:
        case ReaderIntent.menu:
          return;
        case ReaderIntent.next:
        case ReaderIntent.previous:
          navigation.move(
            intent == ReaderIntent.next ? 1 : -1,
            isVertical: isVertical,
            isPageFlip: isPageFlip,
          );
        case ReaderIntent.pin:
          // 今見ている所にしおりを挟む（フォークで追加）。
          // 読み上げ中なら、読んでいる文に挟む
          if (id == null) return;
          final index = readAloud.isActive
              ? readAloud.index
              : document.segmentIndexAtProgress(
                  navigation.currentFraction(
                    isVertical: isVertical,
                    isPageFlip: isPageFlip,
                  ),
                );
          unawaited(
            addPinnedBookmark(
              context,
              ref,
              workId: id,
              document: document,
              segmentIndex: index,
            ),
          );
      }
    }

    // しおりから開いたときは、本文ができるのを待ってその位置へ移る
    useEffect(() {
      final fraction = initialFraction;
      if (fraction == null) return null;
      unawaited(
        navigation.seekWhenReady(
          fraction,
          isVertical: isVertical,
          isPageFlip: isPageFlip,
        ),
      );
      return null;
    }, const []);

    // しおりの場所へ移る
    void goToPin(PinnedBookmark pin) {
      if (isVertical && isPageFlip) {
        final count = navigation.pageCount.value;
        if (count > 1) {
          navigation.jumpToPage((pin.fraction * (count - 1)).round());
        }
      } else {
        navigation.seek(pin.fraction, isVertical: isVertical);
      }
    }

    Future<void> startReadAloud({bool choose = false}) => _startReadAloud(
      context,
      ref,
      readAloud,
      navigation,
      isVertical: isVertical,
      isPageFlip: isPageFlip,
      choose: choose,
    );

    // 始めるボタンと読み上げ中の板は、同じ場所に出す。読み上げ中
    // （一時停止中を含む）は、設定に関わらず出したままにする
    final isReadAloudDockVisible =
        readAloud.isActive ||
        (settings.value?.isReadAloudButtonAlwaysVisible ?? true);
    return ReaderFrame(
      background: colors.background,
      ink: colors.text,
      controlsVisible: chrome.state.controlsVisible,
      controls: AppBar(
        // 本文の色調（生成り・ダークなど）と同じ色にして、境目を作らない
        backgroundColor: colors.background,
        foregroundColor: colors.text,
        titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: colors.text,
        ),
        title: Text(title, overflow: TextOverflow.ellipsis),
        actions: [
          // 長押しで挟んだしおりの一覧（フォークで追加）
          if (id != null)
            IconButton(
              icon: const Icon(Icons.bookmarks_outlined),
              tooltip: 'しおり',
              onPressed: () => unawaited(() async {
                final chosen = await showPinnedBookmarksSheet(
                  context,
                  workId: id,
                );
                if (chosen == null) return;
                final (pin, action) = chosen;
                goToPin(pin);
                if (action == PinAction.readAloud) {
                  await readAloud.playFrom(document.segmentIndexAt(pin.offset));
                }
              }()),
            ),
          KoneriGuideAnchor(
            step: KoneriGuideStep.reader,
            actionLabel: guideSample ? '実際に読ませてみよう' : null,
            onDismiss: guideSample ? closeSample : null,
            onNext: guideSample ? () => unawaited(readAloud.playFrom(0)) : null,
            child: IconButton(
              icon: const Icon(Icons.record_voice_over_outlined),
              tooltip: '読み上げ',
              onPressed: () => unawaited(startReadAloud(choose: true)),
            ),
          ),
          // 読みながら文字サイズ・行の長さなどを変えられるようにする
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
      // ここ1か所で受ける（上の余白も本文の続きとして扱う）
      content: ReaderTouchSurface(
        isVertical: isVertical,
        zones: zones,
        guideOpacity: guideOpacity,
        canPin: id != null,
        onIntent: onReaderIntent,
        // 読み上げ中（一時停止中を含む）だけ、続けて2回のタップを見分ける
        // （見分ける間は、1回のタップが働くのが少し遅れる）
        onDoubleTap: readAloud.isActive ? readAloudFrom : null,
        child: ReaderContentInsets(child: body),
      ),
      positionBar: ReaderPositionBar(
        navigation: navigation,
        isVertical: isVertical,
        isPageFlip: isPageFlip,
        textColor: colors.text,
        controlsVisible: chrome.state.controlsVisible,
        onToggleControls: () => chrome.dispatch(ReaderIntent.menu),
      ),
      readAloudBar: isReadAloudDockVisible
          ? ReadAloudDock(
              controller: readAloud,
              onStart: () => unawaited(startReadAloud()),
              onChooseStart: () => unawaited(startReadAloud(choose: true)),
            )
          : null,
      readAloudBarHeight: readAloudBandHeight(context),
      pinnedPositionBarHeight: pinsBottom ? ReaderPositionBar.height : null,
    );
  }

  /// 今見えている所から、読み上げを始める（一時停止中なら再開する）。
  ///
  /// [choose] なら、どこから読むかを選んでもらう。
  Future<void> _startReadAloud(
    BuildContext context,
    WidgetRef ref,
    ReadAloudController controller,
    ReaderNavigation navigation, {
    required bool isVertical,
    required bool isPageFlip,
    required bool choose,
  }) async {
    final document = controller.document;
    if (document.segments.isEmpty) {
      showNothingToReadAloud(context);
      return;
    }
    if (controller.status == ReadAloudStatus.paused) {
      await controller.resume();
      return;
    }

    final id = workId;
    final saved = id == null
        ? null
        : ref.read(readingPositionsProvider).value?[id];
    final ttsOffset = saved?.ttsOffset;
    final pins = saved?.pins ?? const <PinnedBookmark>[];
    final fraction = navigation.currentFraction(
      isVertical: isVertical,
      isPageFlip: isPageFlip,
    );

    final here = document.segmentIndexAtProgress(fraction);
    if (!choose) {
      await controller.playFrom(here);
      return;
    }
    final choice = await showReadAloudStartSheet(context, [
      ReadAloudStartOption(
        icon: Icons.visibility_outlined,
        title: '今見ている辺りから',
        subtitle: '全体の${(fraction * 100).round()}%の位置',
        segmentIndex: here,
      ),
      if (ttsOffset != null)
        ReadAloudStartOption(
          icon: Icons.history,
          title: '前回読み上げた文から',
          segmentIndex: document.segmentIndexAt(ttsOffset),
        ),
      // 長押しで挟んだしおり（フォークで追加）
      for (final pin in pins)
        ReadAloudStartOption(
          icon: Icons.bookmark,
          title: pin.snippet,
          subtitle: 'しおり・${(pin.fraction * 100).toStringAsFixed(1)}%',
          segmentIndex: document.segmentIndexAt(pin.offset),
        ),
      const ReadAloudStartOption(
        icon: Icons.first_page,
        title: '最初から',
        segmentIndex: 0,
      ),
    ]);
    if (choice == null) return;
    await controller.playFrom(choice);
  }
}

/// 配下のスクロール位置を読書位置として保存・復元するウィジェット。
///
/// Flutter のスクロールは位置を [PageStorage] に書き込み、
/// 生成時に読み戻す。その保存先を差し替えることで、
/// 本文ウィジェットに手を入れずに「続きから読む」を実現する。
class _BookmarkScope extends HookConsumerWidget {
  const _BookmarkScope({
    required this.workId,
    required this.mode,
    required this.child,
  });

  final String workId;
  final String mode;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(readingPositionsProvider.notifier);
    final modeRef = useRef(mode)..value = mode;

    final bucket = useMemoized(
      () => PersistentPageStorageBucket(
        initialValues: {
          ...?ref.read(readingPositionsProvider).value?[workId]?.offsets,
        },
        currentKey: () => modeRef.value,
        // スクロール処理の途中で状態を変えないよう、処理後に反映する
        onWrite: (key, value) => scheduleMicrotask(
          () => notifier.record(workId, mode: key, offset: value),
        ),
      ),
    );

    useEffect(() {
      // 開いた時点で「最近読んだ」作品として記録する
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notifier.record(workId);
      });
      // 画面を閉じたら保留中の保存を確定させる
      return () => unawaited(notifier.flush());
    }, [workId]);

    return NotificationListener<ScrollEndNotification>(
      onNotification: (notification) {
        final metrics = notification.metrics;
        final max = metrics.maxScrollExtent;
        final progress = max <= 0 ? 1.0 : metrics.pixels / max;
        scheduleMicrotask(() => notifier.record(workId, progress: progress));
        return false;
      },
      child: PageStorage(bucket: bucket, child: child),
    );
  }
}
