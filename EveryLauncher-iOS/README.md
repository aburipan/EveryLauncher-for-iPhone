# Every Launcher (iOS / SwiftUI Port)

Android版 `EveryLauncher` のグラスモーフィズムUI・時間帯別の空のアニメーション・天気予報・カレンダー・タイマー/ストップウォッチを再現した SwiftUI 版プロジェクトです。

## GitHub Actions で `.ipa` を自動ビルドする手順

1. このリポジトリを GitHub にプッシュします。
2. GitHub の **Actions** タブを開き、**Build Unsigned IPA** ワークフローを実行します。
3. 完了後、画面下部の **Artifacts** から `EveryLauncher-unsigned-ipa` をダウンロードすると未署名の `.ipa` ファイルが取得できます。
4. 実機へインストールする場合は、AltStore / Sideloadly / TrollStore などの署名・インストールツールをご利用ください。
