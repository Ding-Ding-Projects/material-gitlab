---
stage: AI Coding
group: Code Review
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: コミットメッセージテンプレートを使用すると、GitLabプロジェクトへのコミットに必要な情報がすべて含まれ、適切な形式で記述されるようにすることができます。
title: コミットメッセージテンプレート
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

GitLabでは、コミットテンプレートを使用して、特定の種類のコミットに対するデフォルトメッセージを作成します。これらのテンプレートを使用することで、コミットメッセージを特定の形式に従って記述したり、特定の情報を含めたりすることを推奨できます。ユーザーは、マージリクエストをマージする際に、これらのテンプレートをオーバーライドできます。

コミットテンプレートの構文は、[レビューの提案](reviews/suggestions.md#configure-the-commit-message-for-applied-suggestions)の構文と似ています。

テンプレートを設定していなくても、GitLab Duoを使用して[マージコミットメッセージ](duo_in_merge_requests.md#generate-a-merge-commit-message)を生成することもできます。

## コミットテンプレートを設定する {#configure-commit-templates}

デフォルトのコミットテンプレートに必要な情報が含まれていない場合は、プロジェクトのコミットテンプレートを変更します。

前提条件: 

- プロジェクトのメンテナーまたはオーナーロールが必要です。

これを行うには:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトを見つけます。
1. 左側のサイドバーで、**設定** > **マージリクエスト**を選択します。
1. 作成したいテンプレートの種類に応じて、[**マージコミットのメッセージテンプレート**](#default-template-for-merge-commits)または[**スカッシュコミットのメッセージテンプレート**](#default-template-for-squash-commits)のいずれかにスクロールします。
1. 対象のコミットの種類に応じて、デフォルトのメッセージを入力します。静的テキストと[変数](#supported-variables-in-commit-templates)の両方を使用できます。各テンプレートは500文字に制限されていますが、テンプレートの変数をデータで置き換えた後の最終的なメッセージは、それよりも長くなる場合があります。
1. **変更を保存**を選択します。

## マージコミットのデフォルトテンプレート {#default-template-for-merge-commits}

マージコミットメッセージのデフォルトテンプレートは次のとおりです:

```plaintext
Merge branch '%{source_branch}' into '%{target_branch}'

%{title}

%{issues}

See merge request %{reference}
```

## スカッシュコミットのデフォルトテンプレート {#default-template-for-squash-commits}

[マージ時にコミットをスカッシュ](squash_and_merge.md)するようにプロジェクトを設定している場合、GitLabは次のテンプレートを使用してスカッシュコミットメッセージを作成します:

```plaintext
%{title}
```

## コミットテンプレートでサポートされている変数 {#supported-variables-in-commit-templates}

{{< history >}}

- GitLab 17.1で`merge_request_author`変数が[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/152510)されました。
- GitLab 19.5で`commits_count`変数が[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/383062)されました。

{{< /history >}}

コミットメッセージテンプレートでは、次の変数がサポートされています:

| 変数                                | 説明                                                                                                                                                                                                                                   | 出力例                                                                                                                                                                                   |
|-----------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `%{source_branch}`                      | マージするブランチの名前。                                                                                                                                                                                                              | `my-feature-branch`                                                                                                                                                                              |
| `%{target_branch}`                      | 変更を適用するブランチの名前。                                                                                                                                                                                               | `main`                                                                                                                                                                                           |
| `%{title}`                              | マージリクエストのタイトル。                                                                                                                                                                                                                   | `Fix tests and translations`                                                                                                                                                                     |
| `%{issues}`                             | `Closes <issue numbers>`というフレーズを含む文字列。マージリクエストの説明で言及されているイシューのうち、[イシューのクローズパターン](../issues/managing_issues.md#closing-issues-automatically)に一致するすべてのイシューが含まれます。イシューが言及されていない場合は空になります。 | `Closes #465, #190 and #400`                                                                                                                                                                     |
| `%{description}`                        | マージリクエストの説明。                                                                                                                                                                                                             | `Merge request description.`<br>`Can be multiline.`                                                                                                                                              |
| `%{reference}`                          | マージリクエストへの参照。                                                                                                                                                                                                               | `group-name/project-name!72359`                                                                                                                                                                  |
| `%{local_reference}`                    | マージリクエストへのローカル参照。                                                                                                                                                                                                         | `!72359`                                                                                                                                                                                         |
| `%{source_project_id}`                  | マージリクエストのソースプロジェクトのID。                                                                                                                                                                                                     | `123`                                                                                                                                                                                            |
| `%{first_commit}`                       | マージリクエストの差分の、最初のコミットのメッセージ全文。                                                                                                                                                                                       | `Update README.md`                                                                                                                                                                               |
| `%{first_multiline_commit}`             | メッセージ本文が複数行で、マージコミットではない最初のコミットのメッセージ全文。すべてのコミットが複数行でない場合は、マージリクエストのタイトル。                                                                                   | `Update README.md`<br><br>`Improved project description in readme file.`                                                                                                                         |
| `%{first_multiline_commit_description}` | メッセージ本文が複数行で、マージコミットではない最初のコミットの説明（最初の行/タイトルを除く）。                                                                                                          | `Improved project description in readme file.`                                                                                                                                                   |
| `%{url}`                                | マージリクエストの完全なURL。                                                                                                                                                                                                                | `https://gitlab.com/gitlab-org/gitlab/-/merge_requests/1`                                                                                                                                        |
| `%{reviewed_by}`                        | バッチコメントを使用してレビューを提出したユーザーに基づいた、マージリクエストのレビュアーの行区切りリスト。`Reviewed-by` Gitコミットトレーラー形式。                                                                                 | `Reviewed-by: Sidney Jones <sjones@example.com>`<br> `Reviewed-by: Zhang Wei <zwei@example.com>`                                                                                                |
| `%{approved_by}`                        | `Approved-by` Gitコミットトレーラー形式のマージリクエスト承認者の行区切りリスト。                                                                                                                                              | `Approved-by: Sidney Jones <sjones@example.com>`<br> `Approved-by: Zhang Wei <zwei@example.com>`                                                                                                |
| `%{merged_by}`                          | マージリクエストをマージしたユーザー。                                                                                                                                                                                                            | `Alex Garcia <agarcia@example.com>`                                                                                                                                                              |
| `%{merge_request_author}`               | マージリクエスト作成者の名前とメールアドレス。                                                                                                                                                                                                   | `Zane Doe <zdoe@example.com>`                                                                                                                                                                    |
| `%{co_authored_by}`                     | Gitコミットトレーラーの`Co-authored-by`形式で記述されたコミット作成者の名前とメールアドレス。マージリクエスト内の直近100件のコミットの作成者に限定されます。                                                                                           | `Co-authored-by: Zane Doe <zdoe@example.com>`<br> `Co-authored-by: Blake Smith <bsmith@example.com>`                                                                                            |
| `%{all_commits}`                        | マージリクエスト内のすべてのコミットのメッセージ。直近100件のコミットに限定されます。100 KiBを超えるコミット本文とマージコミットメッセージはスキップされます。                                                                                          | `* Feature introduced`<br><br> `This commit implements feature`<br> `Changelog:added`<br><br> `* Bug fixed`<br><br> `* Documentation improved`<br><br>`This commit introduced better docs.` |
| `%{commits_count}`                      | マージリクエスト内のコミット数。                                                                                                                                                                                                       | `3`                                                                                                                                                                                              |

空の変数のみを含む行は削除されます。削除される行の前後がどちらも空行の場合、前の空行も削除されます。

オープン状態のマージリクエストでコミットメッセージを編集すると、GitLabによってコミットメッセージが再度自動的に更新されます。コミットメッセージをプロジェクトのテンプレートに復元するには、ページを再読み込みします。

## 関連トピック {#related-topics}

- [マージリクエストのタイトルテンプレート](title_templates.md)
- [スカッシュとマージ](squash_and_merge.md)
