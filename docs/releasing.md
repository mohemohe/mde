# Release の自動配布

`.github/workflows/release.yml` は `main` への push で実行されます。Actions の
`Release` → `Run workflow` から `main` を選択して手動実行することもできます。

macOS 26 の GitHub-hosted runner 上で、次の処理を実行します。

1. Developer ID Application 証明書を実行ごとの一時キーチェーンに取り込む。
2. `Release` 構成で Apple Silicon / Intel 対応の Universal アプリをビルドする。
3. 両アーキテクチャの署名、Team ID、Hardened Runtime、タイムスタンプを確認し、デバッグ用の `get-task-allow` が有効なら停止する。
4. `.app` と `/Applications` へのリンクを含む圧縮 DMG を作成し、Developer ID Application 証明書で署名する。
5. Apple の `notarytool` に DMG を提出し、最大 45 分、公証の完了を待つ。
6. `Accepted` を確認して DMG にチケットを staple し、署名・チケット・Gatekeeper の検証を行う。
7. チケット添付後の DMG と SHA-256 を GitHub Releases に公開する。

公開前に一時キーチェーンを削除します。途中で失敗した場合も削除処理を実行し、
公証・検証に成功したファイルだけを公開します。

## 初回設定

Apple Developer Program に加入したチームの **Developer ID Application** 証明書と、
その秘密鍵を含むパスワード付き `.p12` をキーチェーンアクセスから書き出してください。
Apple Development / Apple Distribution / Developer ID Installer 証明書は使えません。
`.p12` には有効な署名 identity を 1 つだけ含めます。

GitHub リポジトリの **Settings → Secrets and variables → Actions** で以下を設定します。

| 名前 | 登録先 | 内容 |
| --- | --- | --- |
| `BUILD_CERTIFICATE_BASE64` | Secret | 秘密鍵を含む `.p12` を Base64 化した値 |
| `P12_PASSWORD` | Secret | `.p12` の書き出しパスワード |
| `APPLE_ID` | Secret または Variable | 公証を行う Apple Account のメールアドレス |
| `APPLE_APP_SPECIFIC_PASSWORD` | Secret | その Apple Account で発行したアプリ用パスワード |
| `APPLE_TEAM_ID` | Secret または Variable | 証明書と Apple Account が所属するチームの Team ID |
| `XCODE_VERSION` | Variable、任意 | runner にインストール済みの Xcode バージョン。既定値は `26.6` |

`APPLE_ID` と `APPLE_TEAM_ID` は Secret を優先し、未設定なら同名の Variable を使います。
認証情報は workflow の環境変数経由でコマンドに渡します。Apple Account の通常の
ログインパスワードではなく、[アプリ用パスワード](https://support.apple.com/102654)を指定してください。
署名証明書のパスワードやアプリ用パスワードを Variable に登録しないでください。

macOS で `.p12` の Base64 をクリップボードへコピーする例です。

```sh
base64 -i DeveloperIDApplication.p12 | pbcopy
```

`.p12`、秘密鍵、パスワードをリポジトリに追加する必要はありません。
一時キーチェーンのパスワードは実行時にランダム生成するため、追加の Secret は不要です。
現在のアプリは特別な capability を使用しないため、provisioning profile は不要です。

リリース公開には自動発行の `GITHUB_TOKEN` と job の `contents: write` 権限を使います。
PAT は不要です。組織のポリシー等でこの権限やタグ作成が制限されている場合は、
この workflow から GitHub Releases を作成できるよう設定してください。

CI が同じ依存を使用できるよう、共有 scheme と
`MDE.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` もコミット対象に含めます。
依存パッケージは `Package.resolved` のバージョン・revision に固定してビルドします。
Xcode は Icon Composer と macOS 26 SDK の API に対応する 26 以降を使用します。

## 配布ファイルとバージョン

タグは `v<MARKETING_VERSION>-build.<run_number>.<run_attempt>` です。
例えば `v1.0-build.42.1` の DMG は `MDE-v1.0-build.42.1-universal.dmg` になります。
配布ファイルは DMG とその `.sha256` のみです。DMG を開き、`MDE.app` を
`Applications` へドラッグしてインストールします。
再実行時も別のタグを作成し、過去の配布ファイルを上書きしません。
`CFBundleVersion` は Actions の `run_number` を使用します。
各実行は通常の Release として公開され、最新の公開結果を `Latest` に設定します。
アプリの対応 OS はプロジェクト設定どおり macOS 15 以降です。

公証の結果・詳細ログは Actions の `notarization-<run_id>-<run_attempt>` artifact に
14 日間保存します。タイムアウトや `Invalid` の場合は公開せずに失敗します。
Apple 側ではタイムアウト後も処理が継続するため、`submission.json` の ID で状況を確認できます。

署名・公証・実際の GitHub Release 公開の確認には、上記の設定を登録したうえで
workflow を実行する必要があります。

## 参照

- [GitHub: macOS runner への Apple 証明書のインポート](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)
- [Apple: 公証の要件](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
- [Apple: 公証 workflow のカスタマイズ](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)
- [GitHub: macOS 26 runner の Xcode 一覧](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md)
