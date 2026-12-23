---
stage: Create
group: Code Review
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: マージリクエストが準備完了になった際に、コードオーナーをレビュアーとして自動的に割り当てます。
title: 自動レビュアー割り当て
---

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.10で、`auto_assign_code_owner_reviewers`[フラグ](../../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/224175)されました。デフォルトでは無効になっています。
- GitLab 19.1で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/239965)になりました。機能フラグ`auto_assign_code_owner_reviewers`は削除されました。

{{< /history >}}

自動レビュアー割り当てを有効にすると、GitLabは、変更されたファイルの[コードオーナー](../../codeowners/_index.md)をマージリクエストのレビュアーとして割り当てます。`CODEOWNERS`ファイルからレビュアーを手動で選択する必要はありません。

## 前提条件 {#prerequisites}

- プロジェクトには[`CODEOWNERS`ファイル](../../codeowners/_index.md)が必要です。
- プロジェクトのメンテナーまたはオーナーロールが必要です。

## 自動レビュアー割り当てを有効にする {#enable-automatic-reviewer-assignment}

プロジェクトの自動レビュアー割り当てを有効にするには:

1. 左側のサイドバーで、**検索または移動先**を選択し、プロジェクトを見つけます。
1. **設定** > **マージリクエスト**を選択します。
1. **自動レビュアー割り当て**セクションに移動します。
1. **すべてのコードオーナーをレビュアーとして自動的に割り当てる**を選択します。
1. **変更を保存**を選択します。

## GitLabがレビュアーを割り当てるタイミング {#when-gitlab-assigns-reviewers}

この設定を有効にすると、GitLabは次の場合にコードオーナーをレビュアーとして割り当てます:

- マージリクエストが準備完了状態で作成された場合。
- ドラフトマージリクエストが準備完了としてマークされた場合。

GitLabは、マージリクエストで変更されたファイルに一致するすべてのコードオーナーを割り当てます。

次の場合、GitLabは自動割り当てをスキップします:

- マージリクエストがドラフトである場合。
- マージリクエストにすでにレビュアーがいる場合。[`@GitLabDuo`](../duo_in_merge_requests.md#use-gitlab-duo-to-review-your-code)はこのチェックから除外されます。
- マージリクエストで変更されたファイルに一致するコードオーナーがいない場合。
- マージリクエストの作成者に、マージリクエストのメタデータを設定する権限がない場合。

## レビュアーの割り当て方法 {#reviewer-assignment-strategy}

{{< history >}}

- **Assign reviewers with GitLab Duo Agent Platform**戦略は、GitLab 19.0で、`dap_powered_recommend_reviewers`という名前の[機能フラグと共に](../../../../administration/feature_flags/_index.md) [導入されました](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/236211)。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> **Assign reviewers with GitLab Duo Agent Platform**戦略の可用性は、機能フラグによって制御されます。詳細については、履歴を参照してください。この機能はテストには利用できますが、本番環境での使用には適していません。

お使いのプロジェクトで[GitLab Duo Agent Platform](../../../../user/duo_agent_platform/_index.md)が利用可能な場合、**自動レビュアー割り当て**セクションには、単一のチェックボックスの代わりに**レビュアー割り当て方法**設定が表示されます。これらのオプションのいずれかを選択してください:

- **レビュアーを自動的に割り当てない**: GitLabはレビュアーを割り当てません。
- **コードオーナーをレビュアーとして割り当てる**: GitLabは、変更されたファイルに一致する`CODEOWNERS`ファイル内のすべてのコードオーナーを割り当てます。
- **GitLab Duo Agent Platformでレビュアーを割り当て**: GitLab Duo Agent Platformは、各承認ルールを満たすために必要な最小人数のレビュアーを推奨し、割り当てます。

### GitLab Duo Agent Platformでレビュアーを割り当てる {#assign-reviewers-with-gitlab-duo-agent-platform}

この方法を選択すると、GitLab Duo Agent Platformはマージリクエストに設定された必須承認ルールを読み取ります。ルールごとに、そのルールを満たすために必要な最小人数のレビュアーを推奨して割り当て、選択理由を説明するメモを追加します。この方法は、コードオーナーだけでなく、すべての種類の承認ルールに適用されます。

GitLab Duo Agent Platformは、ルールの承認者候補から選択する際に、各承認者について次の情報を考慮します:

- [ステータス](../../../profile/_index.md#set-your-status)に基づく対応可能状況。
- レビュー待ちのオープンなマージリクエスト数に基づくレビューのワークロード。
- プロフィールのタイムゾーンに基づく現地時刻。
- 最近のアクティビティ。

GitLabは、コードオーナーを割り当てる方法と同様に、マージリクエストが準備完了になった時点でレビュアーを割り当てます。推奨処理はバックグラウンドで実行されるため、レビュアーが表示されるまでに少し時間がかかる場合があります。GitLabは、必要な承認数がゼロの承認ルールを無視します。

## 関連トピック {#related-topics}

- [コードオーナー](../../codeowners/_index.md)
- [マージリクエストのレビュー](_index.md)
- [マージリクエスト承認ルール](../approvals/rules.md)
