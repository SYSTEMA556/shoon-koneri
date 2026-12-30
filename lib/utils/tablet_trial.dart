/// タブレットで試すための版か（フォークで追加・お試し）。
///
/// CI がこの枝の APK を作るときだけ `--dart-define=TABLET_TRIAL=true` を渡す。
/// 読書画面を、操作バーを出した状態で開く。
const bool tabletTrial = bool.fromEnvironment('TABLET_TRIAL');
