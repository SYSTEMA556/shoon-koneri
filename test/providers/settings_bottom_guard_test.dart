import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:novelty/repositories/preferences_repository.dart';
import 'package:novelty/utils/settings_provider.dart';

import 'settings_provider_rollback_test.mocks.dart';

/// 読書画面の下の端の、触っても何も起きない領域（誤操作よけ）の設定の既定値。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockPreferencesRepository prefs;
  late ProviderContainer container;

  setUp(() {
    prefs = MockPreferencesRepository();
    when(prefs.getInt(any)).thenAnswer((_) async => null);
    when(prefs.getDouble(any)).thenAnswer((_) async => null);
    when(prefs.getString(any)).thenAnswer((_) async => null);
    when(prefs.getBool(any)).thenAnswer((_) async => null);
    container = ProviderContainer(
      overrides: [preferencesRepositoryProvider.overrideWithValue(prefs)],
    );
  });

  tearDown(() => container.dispose());

  test('既定は 0%（触っても何も起きない領域を作らない）', () {
    expect(AppSettings.defaultBottomGuardPercent, 0);
    const settings = AppSettings(
      isVertical: false,
      fontSize: 16,
      themeMode: ThemeMode.system,
      lineHeight: 1.5,
      isIncognito: false,
      isPageFlip: false,
      isRubyEnabled: true,
    );
    expect(settings.bottomGuardPercent, 0);
  });

  test('何も保存していなければ、既定の 0% になる', () async {
    final settings = await container.read(settingsProvider.future);

    expect(settings.bottomGuardPercent, 0);
  });

  test('自分で選んで保存した値は、そのまま使う', () async {
    when(prefs.getInt('bottom_guard_percent')).thenAnswer((_) async => 10);

    final settings = await container.read(settingsProvider.future);

    expect(settings.bottomGuardPercent, 10);
  });
}
