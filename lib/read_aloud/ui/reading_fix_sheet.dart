/// 「よみがなを修正」シート（フォークで追加）。
///
/// 開くと読み上げを止め、今の文と1つ前の文を大きく出す。直したい言葉を押して、
/// 読みを打つだけで登録できる。保存すると、その言葉のある文から読み直す。
/// 登録先は、いつもの読み方の辞書（reading_dictionary.dart）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/pronunciation/fixable_words.dart';
import 'package:novelty/read_aloud/pronunciation/reading_dictionary.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 「よみがなを修正」シートを出す。
Future<void> showReadingFixSheet(
  BuildContext context,
  ReadAloudController controller,
) async {
  final wasPlaying = controller.isPlaying;
  if (wasPlaying) await controller.pause();
  if (!context.mounted) return;
  final from = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ReadingFixSheet(controller: controller),
  );
  if (controller.isClosed) return;
  if (from != null) {
    await controller.playFrom(from);
  } else if (wasPlaying) {
    await controller.resume();
  }
}

class _ReadingFixSheet extends StatefulWidget {
  const _ReadingFixSheet({required this.controller});

  final ReadAloudController controller;

  @override
  State<_ReadingFixSheet> createState() => _ReadingFixSheetState();
}

class _ReadingFixSheetState extends State<_ReadingFixSheet> {
  final _word = TextEditingController();
  final _reading = TextEditingController();
  final _readingFocus = FocusNode();
  final ReadingDictionary _dictionary = ReadingDictionary.shared;

  // 押した言葉のある文（読み直しを始める文）
  int? _segment;
  late bool _onlyThisWork = _scope != null;

  // 一度保存を押したあとは、足りない欄に理由を出す
  bool _hasTriedToSave = false;

  String? get _scope => widget.controller.dictionaryScope;

  @override
  void dispose() {
    _word.dispose();
    _reading.dispose();
    _readingFocus.dispose();
    super.dispose();
  }

  void _choose(String word, int segment) {
    final known = _dictionary
        .rulesFor(_scope)
        .where((rule) => rule.surface == word)
        .lastOrNull;
    setState(() {
      _segment = segment;
      _word.text = word;
      _reading.text = known?.reading ?? '';
    });
    _readingFocus.requestFocus();
  }

  /// 「直す言葉」の欄に出す、保存できない理由（無ければ null）。
  String? get _wordError => _word.text.trim().isEmpty
      ? '直したい言葉を、上から押すか入力してください'
      : null;

  /// 「正しい読み」の欄に出す、保存できない理由（無ければ null）。
  String? get _readingError =>
      _reading.text.trim().isEmpty ? '読みを入れてください' : null;

  Future<void> _save() async {
    final canSave = _wordError == null && _readingError == null;
    if (!canSave) {
      setState(() => _hasTriedToSave = true);
      return;
    }
    final navigator = Navigator.of(context);
    await _dictionary.put(
      ReadingRule(
        surface: _word.text.trim(),
        reading: _reading.text.trim(),
        scope: _onlyThisWork
            ? (_scope ?? ReadingRule.globalScope)
            : ReadingRule.globalScope,
      ),
    );
    if (!mounted) return;
    navigator.pop(_segment ?? widget.controller.index);
  }

  // 欄の下の説明と理由は、狭い画面や大きな文字でも切れないよう折り返す
  static const int _noteMaxLines = 3;

  // 区切った言葉の間。離しすぎると、ひと続きの文に見えなくなる
  static const double _partGap = 2;

  Widget _sentence(BuildContext context, String label, int index) {
    final theme = Theme.of(context);
    final style = theme.textTheme.titleMedium?.copyWith(height: 1.4);
    final text = widget.controller.document.segments[index].text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: theme.textTheme.labelLarge),
        const SizedBox(height: NoveltySpace.xs),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: _partGap,
          runSpacing: NoveltySpace.xs,
          children: [
            for (final part in splitFixableWords(text))
              if (part.isWord)
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(part.text, style: style),
                  selected: _segment == index && _word.text == part.text,
                  onSelected: (_) => _choose(part.text, index),
                )
              else
                Text(part.text, style: style),
          ],
        ),
        const SizedBox(height: NoveltySpace.l),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final segments = widget.controller.document.segments;
    final now = widget.controller.index;
    return SingleChildScrollView(
      padding: sheetPaddingAboveKeyboard(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'よみがなを修正',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: '直さずに閉じる',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Text('直したい言葉を押してください'),
          const SizedBox(height: NoveltySpace.l),
          if (now > 0 && now <= segments.length)
            _sentence(context, 'ひとつ前の文', now - 1),
          if (now < segments.length) _sentence(context, '今の文', now),
          TextField(
            controller: _word,
            decoration: InputDecoration(
              labelText: '直す言葉',
              helperText: '押した言葉が入ります。文字を足したり消したりできます',
              helperMaxLines: _noteMaxLines,
              errorText: _hasTriedToSave ? _wordError : null,
              errorMaxLines: _noteMaxLines,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: NoveltySpace.m),
          TextField(
            controller: _reading,
            focusNode: _readingFocus,
            decoration: InputDecoration(
              labelText: '正しい読み',
              helperText: 'ひらがなかカタカナで入れてください',
              helperMaxLines: _noteMaxLines,
              errorText: _hasTriedToSave ? _readingError : null,
              errorMaxLines: _noteMaxLines,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => unawaited(_save()),
          ),
          const SizedBox(height: NoveltySpace.l),
          if (_scope != null)
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('この作品だけ')),
                ButtonSegment(value: false, label: Text('すべての作品')),
              ],
              selected: {_onlyThisWork},
              onSelectionChanged: (v) =>
                  setState(() => _onlyThisWork = v.first),
            ),
          const SizedBox(height: NoveltySpace.l),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, primaryButtonMinHeight),
            ),
            onPressed: () => unawaited(_save()),
            child: const Text('保存して読み直す'),
          ),
        ],
      ),
    );
  }
}
