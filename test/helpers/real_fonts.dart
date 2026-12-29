import 'dart:io';

import 'package:flutter/services.dart';
import 'package:novelty/utils/font_family.dart';
import 'package:path/path.dart' as p;

/// 本物のフォント（Noto Sans JP・源暎こぶり明朝・Material Icons）を読み込む。
///
/// テストの既定のフォントは、どの文字も四角で描く。見本の画像と比べる検査で
/// 文字まで確かめたいときに、`setUpAll` で呼ぶ。
/// フォントの描き方は OS で少し違うので、見本は CI と同じ環境で作る。
Future<void> loadRealFonts() async {
  Future<void> load(String family, String path) async {
    final bytes = await File(path).readAsBytes();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }

  const jp = 'assets/fonts/NotoSansJP.ttf';
  // 指定の無い文字（Roboto）も日本語のフォントで描く
  for (final family in [appUiFontFamily, 'Roboto', '.SF UI Text']) {
    await load(family, jp);
  }
  await load('GenEiKoburiMincho', 'assets/fonts/GenEiKoburiMin6-R.ttf');
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      p.normalize(
        p.join(p.dirname(Platform.resolvedExecutable), '../../../../..'),
      );
  final icons = p.join(
    root,
    'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (File(icons).existsSync()) await load('MaterialIcons', icons);
}
