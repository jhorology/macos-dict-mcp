# macos-dict-mcp

macOS 標準の「辞書」アプリで有効になっている辞書を、Model Context Protocol（MCP）経由で AI から利用するためのローカル MCP サーバーです。

Swift による MCP サーバーの実装を学ぶことも目的としています。現在は標準入出力（stdio）での接続に対応しています。

## 動作環境

- macOS 15 以降
- Swift 6.2.3 以降
- Swift Package Manager
- stdio 接続に対応した MCP クライアント

macOS の Dictionary Services を利用するため、検索対象の辞書によっては事前に「辞書」アプリで有効化やダウンロードが必要です。

## ビルドとインストール

リポジトリのルートで `install.sh` を実行します。リリースビルド、`strip` による軽量化、`~/.local/bin` へのインストールをまとめて行います。

```sh
./install.sh
```

インストール先を変更する場合は `INSTALL_DIR` を指定できます。

```sh
INSTALL_DIR="$HOME/bin" ./install.sh
```

ソースコードを変更した場合は、再度 `./install.sh` を実行します。開発中はリポジトリで `swift run macos-dict-mcp` を実行することもできます。

## MCP クライアントの設定

以下の設定例中の `/Users/yourname` は、自分のホームディレクトリの絶対パスに置き換えてください。実行ファイルのパスは次のコマンドで確認できます。

```sh
echo "$HOME/.local/bin/macos-dict-mcp"
```

### Codex CLI

CLI から MCP サーバーを登録します。

```sh
codex mcp add macos-dict-mcp -- "$HOME/.local/bin/macos-dict-mcp"
codex mcp list
```

設定ファイル `~/.codex/config.toml` を直接編集する場合は、次のように設定します。

```toml
[mcp_servers.macos-dict-mcp]
command = "/Users/yourname/.local/bin/macos-dict-mcp"
args = []
```

新しい Codex セッションを開始し、`/mcp` で接続を確認できます。詳細は [Codex の MCP ドキュメント](https://developers.openai.com/codex/mcp/) を参照してください。

### Claude Desktop

`~/Library/Application Support/Claude/claude_desktop_config.json` に MCP サーバーの設定を追加します。既存の `mcpServers` がある場合は、その中に `macos-dict-mcp` を追加してください。

```json
{
  "mcpServers": {
    "macos-dict-mcp": {
      "command": "/Users/yourname/.local/bin/macos-dict-mcp",
      "args": []
    }
  }
}
```

設定後は Claude Desktop を再起動します。詳細は [ローカル MCP サーバーへの接続](https://modelcontextprotocol.io/docs/2026-07-28/develop/connect-local-servers) を参照してください。

## MCP ツール

### `list_dictionaries`

「辞書」アプリで現在有効になっている辞書を一覧取得します。

引数はありません。

戻り値の例（実際の一覧はユーザーの辞書設定によって変わります）。

```json
{
  "dictionaries": [
    {
      "name": "New Oxford American Dictionary",
      "identifier": "com.apple.dictionary.NOAD"
    },
    {
      "name": "スーパー大辞林",
      "identifier": "com.apple.dictionary.ja.Daijirin"
    }
  ]
}
```

### `lookup_word`

有効な辞書を検索し、該当する見出し語と語釈を取得します。

| 引数 | 型 | 必須 | 説明 |
| --- | --- | --- | --- |
| `term` | string | はい | 検索する単語または語句 |
| `dictionary` | string | いいえ | 辞書の表示名または識別子。省略・空文字・`null` の場合は有効な全辞書を検索 |
| `max_results` | integer | いいえ | 返す結果件数の上限（1 以上）。省略時は全件 |
| `max_definition_chars` | integer | いいえ | 1 エントリあたりの語釈の最大文字数（1 以上）。超過時は末尾に `…` を付けて切り詰め、`truncated: true` を付与 |

全辞書を検索する場合の引数例です。

```json
{
  "term": "apple"
}
```

特定の辞書を指定する場合の引数例です。`list_dictionaries` の戻り値から表示名または識別子を指定します。

```json
{
  "term": "apple",
  "dictionary": "com.apple.dictionary.NOAD"
}
```

戻り値の形式は次のとおりです。`definition` には実際の辞書のプレーンテキストの語釈が入ります。

```json
{
  "results": [
    {
      "headword": "apple",
      "dictionary": "New Oxford American Dictionary",
      "dictionary_identifier": "com.apple.dictionary.NOAD",
      "definition": "（語釈テキスト）"
    }
  ]
}
```

同じ辞書に複数の該当項目がある場合は、それぞれを返します。`max_definition_chars` により語釈が切り詰められた項目には `"truncated": true` が付与されます。該当項目がなければ `{"results": []}` を返し、指定された辞書が有効でない場合や必須引数に誤りがある場合はツールエラーを返します。

両ツールには読み取り専用の MCP Tool Annotations（`readOnlyHint` 等）と `outputSchema` を設定しており、`structuredContent` に加えて同じ内容を JSON 文字列として `content` にも返します。

## 動作確認用のプロンプト

MCP クライアントに接続した後、次のプロンプトを入力して動作を確認できます。

| 確認内容 | プロンプト例 |
| --- | --- |
| 辞書一覧 | macos-dict-mcp の `list_dictionaries` を使い、現在利用できる辞書の表示名と識別子を一覧表示してください。 |
| 英単語検索 | macos-dict-mcp の `lookup_word` を使い、有効な全辞書から「apple」を検索し、辞書ごとに語釈を整理してください。 |
| 日本語検索 | macos-dict-mcp を使って「東京」を検索し、見つかった見出し語と辞書名、語釈を教えてください。 |
| 辞書の絞り込み | まず `list_dictionaries` で利用できる英英辞書を確認し、その辞書だけを指定して「running」を検索してください。 |
| 辞書の比較 | macos-dict-mcp を使って「自然」を検索し、国語辞書と和英辞書の語釈を比較してください。両方が有効な場合は辞書名も示してください。 |
| 該当なし | `lookup_word` で「qzxzqzxnotaword」を検索し、見つからなければその旨を教えてください。 |

検索語や辞書によって結果が異なります。必要に応じて「辞書」アプリの設定で対象の辞書を有効にしてください。

## `AGENTS.md` の設定例

Codex などから辞書を用途に応じて選択させたい場合は、利用するプロジェクトの `AGENTS.md` に次のような指示を追加できます。以下は開発環境の `list_dictionaries` で確認した5種類の辞書に対応する例です。

```markdown
## 辞書の利用

単語の意味・用法、翻訳、類義語、Apple の用語を確認する場合は、macos-dict-mcp を活用する。
最初に `list_dictionaries` で有効な辞書を確認し、目的に合った辞書の識別子を `lookup_word` の `dictionary` に指定する。

### 辞書の使い分け

| 辞書 | 識別子 | 適した用途 |
| --- | --- | --- |
| New Oxford American Dictionary | `com.apple.dictionary.NOAD` | 英単語の正確な意味、語義の違い、品詞、発音、英語での用例 |
| Oxford American Writer’s Thesaurus | `com.apple.dictionary.OAWT` | 英語の類義語・反意語、英作文や英文の言い換え、語彙の選択 |
| スーパー大辞林 | `com.apple.dictionary.ja.Daijirin` | 日本語の意味、読み方、慣用表現、語源、表記や用法の確認 |
| ウィズダム英和辞典 / ウィズダム和英辞典 | `com.apple.dictionary.ja-en.WISDOM` | 日英翻訳・英日翻訳、英単語の訳語、自然な英語表現、語法や例文 |
| Apple Dictionary | `com.apple.dictionary.AppleDictionary` | macOS・iOS の機能名、Apple 製品やサービスの用語の確認 |

### 利用例

- `serendipity` の英語での意味を確認するには、英英辞典を使う。
- 英文で `happy` の言い換えを探すには、英語類語辞典を使う。
- 「自然」の日本語としての意味や読み方を確認するには、大辞林を使う。
- 「自然」を英訳するには、ウィズダム和英辞典を使う。`natural` の訳語を調べる場合も同じ辞書を指定する。
- `AirDrop` や `Handoff` の意味を確認するには、Apple Dictionary を使う。

### 検索と回答のルール

- 文脈に合った語義を選ぶ。翻訳や英文推敲では、必要に応じて英英辞典・英和和英辞典・英語類語辞典を組み合わせる。
- 指定した辞書に結果がない場合は、見出し語の原形や別の表記で再検索するか、目的に合う別の有効な辞書を検索する。
- 複数の辞書を比較する必要がある場合は、関連する辞書を個別に検索するか、`dictionary` を省略して全辞書から検索する。
- 回答には参照した辞書名を添える。語釈に基づく説明と文脈に応じた翻訳・推敲の提案を区別する。
- 該当する辞書が有効でない場合や検索結果がない場合は、その旨を伝える。
```

## MCP Inspector での動作確認

AI を通さずに MCP プロトコルやツールの動作を確認するには、[MCP Inspector](https://modelcontextprotocol.io/docs/2026-07-28/tools/inspector) を使用できます。Node.js と npm が必要です。

```sh
npx -y @modelcontextprotocol/inspector "$HOME/.local/bin/macos-dict-mcp"
```

Inspector の Web UI で接続し、Tools から `list_dictionaries` と `lookup_word` を実行できます。`lookup_word` の `term` に `apple` や `東京` を指定して確認してください。

## ログ

ログは標準エラー出力と、次のファイルに出力されます。

```text
~/Library/Logs/macos-dict-mcp/server.log
```

```sh
tail -f "$HOME/Library/Logs/macos-dict-mcp/server.log"
```

標準出力は MCP の JSON-RPC メッセージに使用します。サーバーを単独で起動すると、標準入力からリクエストを受け取るまで待機します。

## 開発

```sh
# デバッグビルド
swift build

# テスト実行
swift test

# フォーマット（.swift-format の設定を使用）
swift format --in-place --recursive Sources Tests

# Lint チェック
swift format lint --recursive Sources Tests
```

### ソース構成

| ファイル | 役割 |
| --- | --- |
| `Sources/macos-dict-mcp/main.swift` | MCP サーバーの起動、stdio transport、ログ設定 |
| `Sources/macos-dict-mcp/DictionaryTools.swift` | ツール登録、入力検証、MCP レスポンスの生成 |
| `Sources/macos-dict-mcp/DictionaryService.swift` | 辞書の列挙と見出し語・語釈の検索 |
| `Sources/Utilities/SimpleFileLogHandler.swift` | swift-log 用のファイルログハンドラー、ログローテーション |

MCP のプロトコル処理には [Swift MCP SDK](https://github.com/modelcontextprotocol/swift-sdk)、ロギングには [swift-log](https://github.com/apple/swift-log)、コード整形には [swift-format](https://github.com/swiftlang/swift-format) を使用しています。

## 非公開 API について

辞書の列挙と見出し語・語釈の取得には、Dictionary Services の非公開 API を `@_silgen_name` で宣言して利用しています。macOS のアップデートによって API の仕様や動作が変わる可能性があります。

現在の実装はローカルでの stdio 接続を想定しています。将来的には HTTP transport への対応も検討しています。
