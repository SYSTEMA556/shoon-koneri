/// 「よみがなを修正」シート（フォークで追加）。
///
/// 開くと読み上げを止め、今の文と1つ前の文を大きく出す。直したい言葉を押して、
/// 読みを打つだけで登録できる。保存すると、その言葉のある文から読み直す。
/// 登録先は、いつもの読み方の辞書（reading_dictionary.dart）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/pronunciation/reading_dictionary.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';

/// 文を、押せる言葉とそれ以外に分ける。
///
/// 言葉とみなすのは、漢字・カタカナ・英字の続き。
List<({String text, bool isWord})> splitFixableWords(String sentence) {
  final word = RegExp('[㐀-鿿々〆ヶ]+|[ァ-ヴー]+|[A-Za-zＡ-Ｚａ-ｚ]+');
  final parts = <({String text, bool isWord})>[];
  var end = 0;
  for (final match in word.allMatches(sentence)) {
    if (match.start > end) {
      parts.add((text: sentence.substring(end, match.start), isWord: false));
    }
    parts.add((text: match[0]!, isWord: true));
    end = match.end;
  }
  if (end < sentence.length) {
    parts.add((text: sentence.substring(end), isWord: false));
  }
  return parts;
}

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

  bool get _canSave =>
      _word.text.trim().isNotEmpty && _reading.text.trim().isNotEmpty;

  Future<void> _save() async {
    if (!_canSave) return;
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

  Widget _sentence(BuildContext context, String label, int index) {
    final theme = Theme.of(context);
    final style = theme.textTheme.titleMedium?.copyWith(height: 1.4);
    final text = widget.controller.document.segments[index].text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2,
          runSpacing: 4,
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
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final segments = widget.controller.document.segments;
    final now = widget.controller.index;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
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
          const SizedBox(height: 16),
          if (now > 0 && now <= segments.length)
            _sentence(context, 'ひとつ前の文', now - 1),
          if (now < segments.length) _sentence(context, '今の文', now),
          TextField(
            controller: _word,
            decoration: const InputDecoration(
              labelText: '直す言葉（長すぎたら、ここで削れます）',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reading,
            focusNode: _readingFocus,
            decoration: const InputDecoration(
              labelText: '正しい読み（ひらがな・カタカナ）',
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => unawaited(_save()),
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
            onPressed: _canSave ? () => unawaited(_save()) : null,
            child: const Text('保存して読み直す'),
          ),
        ],
      ),
    );
  }
}
