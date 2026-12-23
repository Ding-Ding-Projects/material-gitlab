---
stage: Plan
group: Planner Intelligence
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: リッチテキストエディタ
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.2でリッチテキストエディタが[新しいユーザーのデフォルトエディタとして設定](https://gitlab.com/gitlab-org/gitlab/-/issues/536611)されました。

{{< /history >}}

GitLabでは、新規ユーザーのデフォルトのテキストエディタはリッチテキストエディタです。

リッチテキストエディタは、次の場所で使用できます:

- [Wiki](project/wiki/_index.md)
- イシュー
- エピック
- マージリクエスト
- [デザイン](project/issues/design_management.md)

このエディタには、次の機能があります:

- 太字、斜体、ブロック引用、見出し、インラインコードなど、テキストの書式を設定する。
- 順序付きリスト、順序なしリスト、チェックリストの書式を設定する。
- リンク、添付ファイル、画像、動画、オーディオを挿入する。
- テーブル構造を作成、編集する。
- 構文ハイライト付きのコードブロックを挿入し、書式を設定する。
- Mermaid、PlantUML、Krokiのダイアグラムをリアルタイムでプレビューする。

GitLabのより多くの場所でリッチテキストエディタを使用できるようにする取り組みの進捗については、[エピック7098](https://gitlab.com/groups/gitlab-org/-/epics/7098)を参照してください。

## リッチテキストエディタに切り替える {#switch-to-the-rich-text-editor}

リッチテキストエディタを使用して、説明やWikiページを編集したり、コメントを追加したりできます。

リッチテキストエディタに切り替えるには: テキストボックスの左下隅で、**リッチテキスト編集に切り替える**を選択します。

## プレーンテキストエディタに切り替える {#switch-to-the-plain-text-editor}

テキストボックスにMarkdownのソースコードを入力する場合は、プレーンテキストエディタに戻します。

プレーンテキストエディタに切り替えるには: テキストボックスの左下隅で、**テキスト編集に切り替える**を選択します。

![左下に「プレーンテキスト編集に切り替える」テキストボックスが表示されている、リッチテキスト編集モードのテキストエディタ](img/rich_text_editor_01_v16_2.png)

## GitLab Flavored Markdownとの互換性 {#compatibility-with-gitlab-flavored-markdown}

リッチテキストエディタは、[GitLab Flavored Markdown](markdown.md)と完全に互換性があります。そのため、データを失うことなく、プレーンテキストモードとリッチテキストモードを切り替えることができます。

### 入力ルール {#input-rules}

リッチテキストエディタは、Markdownを入力するのと同じ感覚でリッチコンテンツを編集できる入力ルールにも対応しています。

サポートされている入力ルール:

| 入力ルールの構文                                         | 挿入されるコンテンツ     |
| --------------------------------------------------------- | -------------------- |
| `# Heading 1`から`###### Heading 6`                  | レベル1から6の見出し |
| `**bold**`または`__bold__`                                  | 太字のテキスト            |
| `_italics_`または`*italics*`                                | 斜体のテキスト      |
| `~~strike~~`                                              | 取り消し線        |
| `[link](https://example.com)`                             | ハイパーリンク            |
| `code`                                                    | インラインコード          |
| ` ```rb ` + <kbd>Enter</kbd><br> ` ```js ` + <kbd>Enter</kbd> | コードブロック      |
| `* List item`、または<br> `- List item`、または<br> `+ List item` | 順序なしリスト       |
| `1. List item`                                            | 番号付きリスト        |
| `<details>`                                               | 折りたたみ可能なセクション  |

## テーブル {#tables}

Markdownのソースコードを直接編集する場合とは異なり、リッチテキストエディタでは、テーブルのセル内に段落、リスト項目、ダイアグラム（さらには別のテーブルも！）などのブロックコンテンツを挿入できます。

### テーブルを挿入する {#insert-a-table}

テーブルを挿入するには:

1. **表を挿入** {{< icon name="table" >}}を選択します。
1. ドロップダウンリストから、新しいテーブルの行数と列数を選択します。

![3行3列のテーブルサイズセレクター。](img/rich_text_editor_02_v16_2.png)

### テーブルを編集する {#edit-a-table}

テーブルセル内で、メニューを使用して行や列を挿入または削除できます。

メニューを開くには: セルの右上隅で、シェブロン{{< icon name="chevron-down" >}}を選択します。

![テーブル操作を示すアクティブなシェブロンメニュー。](img/rich_text_editor_03_v16_2.png)

### 複数のセルを操作する {#operations-on-multiple-cells}

複数のセルを選択して、結合または分割できます。

選択したセルを1つに結合するには:

1. 1つのセルを選択し、カーソルをドラッグして複数のセルを選択します。
1. セルの右上隅で、シェブロン{{< icon name="chevron-down" >}} > **N個のセルを結合**を選択します。

結合されたセルを分割するには: セルの右上隅で、シェブロン{{< icon name="chevron-down" >}} > **セルを分割**を選択します。

### テーブルのセルに貼り付ける {#paste-into-a-table-cell}

{{< history >}}

- GitLab 19.4でテーブルメニューの貼り付けアクションが[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/627112)されました。
- GitLab 19.4でテーブルのセルに貼り付けるためのキーボードショートカットが[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/627699)されました。

{{< /history >}}

<kbd>Control</kbd>+<kbd>V</kbd>（macOSでは<kbd>Command</kbd>+<kbd>V</kbd>）を押すと、デフォルトでは、コピーしたセルがテーブルに統合されます。

コンテンツを貼り付ける方法を選択するには:

1. 貼り付け先のセルの右上隅で、シェブロン{{< icon name="chevron-down" >}}を選択します。
1. 次のいずれかのオプションを選択します:
   - **セルに貼り付け**: コピーしたコンテンツをカーソル位置に挿入します。コピーしたテーブルは、セル内にネストされたテーブルになります。
   - **テーブルに貼り付けて結合**: コピーしたセルをテーブル全体に配置します（デフォルトの動作）。

各オプションのラベルの横には、対応するキーボードショートカットも表示されます。メニューを開かずに、コピーしたテーブルをネストされたテーブルとして貼り付けるには、テーブルのセル内にカーソルを置きます。次に、<kbd>Control</kbd>+<kbd>Alt</kbd>+<kbd>V</kbd>（macOSでは<kbd>Command</kbd>+<kbd>Option</kbd>+<kbd>V</kbd>）を押します。

いずれかのオプションを初めて使用する際に、ブラウザからクリップボードの読み取り権限を求められる場合があります。

> [!note]
> GitLab Self-Managedでは、インスタンスがプレーンHTTPで提供されている場合、貼り付けオプションとキーボードショートカットは利用できません。これらの機能には、ブラウザからクリップボードへのアクセスが必要ですが、ブラウザはHTTPSまたは`localhost`経由で提供されるページでのみ、このアクセスを許可します。

## ダイアグラムを挿入する {#insert-diagrams}

[Mermaid](https://mermaidjs.github.io/)と[PlantUML](https://plantuml.com/)のダイアグラムを挿入し、ダイアグラムのコードを入力しながらリアルタイムでプレビューできます。

ダイアグラムを挿入するには:

1. テキストボックスの上部バーで、{{< icon name="plus" >}} **その他のオプション**を選択し、次に**Mermaidダイアグラム**または**PlantUMLダイアグラム**を選択します。
1. ダイアグラムのコードを入力します。テキストボックスにダイアグラムのプレビューが表示されます。

![リッチテキストエディタでLR構文を使用して左から右に流れるフローチャートを作成したmermaidダイアグラムのプレビュー](img/rich_text_editor_04_v16_2.png)

## 関連トピック {#related-topics}

- [デフォルトのテキストエディタを設定する](profile/preferences.md#set-the-default-text-editor)
- リッチテキストエディタの[キーボードショートカット](shortcuts.md#rich-text-editor)
- [GitLab Flavored Markdown](markdown.md)
