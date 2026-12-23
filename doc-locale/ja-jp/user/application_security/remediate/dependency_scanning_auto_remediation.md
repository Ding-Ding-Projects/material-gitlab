---
stage: Application Security Testing
group: Composition Analysis
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: 依存関係スキャン自動修正
description: 脆弱な依存関係を修正するためのマージリクエストを自動的に作成します。
---

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated
- ステータス: ベータ版

{{< /details >}}

{{< history >}}

- GitLab 19.0で`dependency_management_auto_remediation`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[実験的機能](../../../policy/development_stages_support.md#experiment)として[導入](https://gitlab.com/groups/gitlab-org/-/work_items/17403)されました。デフォルトでは無効になっています。
- GitLab 19.2で[ベータ版](https://gitlab.com/groups/gitlab-org/-/work_items/604588)に[移行](../../../policy/development_stages_support.md#beta)しました。この`dependency_management_auto_remediation`機能フラグはデフォルトで有効になっています。
- GitLab 19.2で`enable_dependency_bump_breaking_changes`[機能フラグ](../../../administration/feature_flags/_index.md)とともにエージェントによる破壊的変更の解決が[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/603392)されました。デフォルトでは無効になっています。

{{< /history >}}

依存関係スキャンの自動修正では、脆弱性のある依存関係について、脆弱性のないバージョンが利用可能な場合、そのバージョンに更新するマージリクエストが作成されます。サービスアカウントが人の介入なしでマージリクエストを作成し、その後、通常のレビューおよび承認プロセスが行われます。

ベータ版では、依存関係スキャンの自動修正は、個別に設定可能な2つの機能をサポートしています:

- 依存バージョンの更新: GitLabは、脆弱性のある依存関係を更新するマージリクエストを作成します。
- エージェントによる破壊的変更の解決: バージョンアップによって、破壊的変更に起因するパイプラインの失敗が発生した場合、GitLab Duoがその解決を試みます。詳細については、[エージェントによる破壊的変更の解決を有効にする](#enable-agentic-breaking-change-resolution)を参照してください。

一般提供に向けたロードマップについては、[エピック19244](https://gitlab.com/groups/gitlab-org/-/work_items/19244)を参照してください。

## 依存関係スキャンの自動修正をオンにする {#turn-on-dependency-scanning-auto-remediation}

前提条件: 

- プロジェクトで`dependency_management_auto_remediation`[機能フラグ](../../../administration/feature_flags/_index.md)を有効にする必要があります。このフラグは、GitLab 19.2でデフォルトで有効になっています。
- [依存関係スキャン](../dependency_scanning/_index.md)が有効で、結果が生成されている必要があります。
- プロジェクトで、[サポートされているパッケージマネージャー](#supported-package-managers)を使用している必要があります。
- 依存関係スキャンの自動修正プロファイルがプロジェクトに関連付けられている必要があります。手順については、[依存関係スキャンの自動修正プロファイル](../configuration/security_configuration_profiles.md#dependency-scanning-auto-remediation-profile)を参照してください。

脆弱性の検出と自動修正をトリガーするには、パイプラインを実行します。利用可能な修正がある脆弱性をGitLabが検出すると、依存関係スキャンの自動修正が自動的にトリガーされます。

## 依存関係のバージョンアップの仕組み {#how-dependency-version-bumps-work}

この動作は、依存関係スキャンの自動修正プロファイルによって制御されます。デフォルトのプロファイルでは、次の設定が使用されます:

- 重大度のしきい値: GitLabは、重大度が`high`以上の脆弱性を修正します。
- クールダウン期間: GitLabは、過去7日以内にリリースされた修正バージョンを除外します。
- アップグレードポリシー: [エージェントによる破壊的変更の解決](#enable-agentic-breaking-change-resolution)が有効になっている場合を除き、GitLabはパッチバージョンおよびマイナーバージョンのアップグレードのみを提案します。
- オープン状態のマージリクエストの上限: プロジェクトごとに一度にオープン状態にできる自動修正マージリクエストは最大10件です。既存のマージリクエストがマージまたはクローズされるまで、GitLabは新しいマージリクエストを作成しません。

各パイプラインの実行後、GitLabはこれらの値に対して依存スキャン結果をチェックします。各対象脆弱性について:

1. GitLabは、破壊的変更を伴わない最も近いアップグレードパスを特定します。
1. サービスアカウントが、関連するマニフェストファイルを更新するマージリクエストを作成します。
1. GitLabが、プロジェクトのアクティブなメンテナーをレビュアーとして割り当てます。アクティブなメンテナーが存在しない場合、レビュアーが割り当てられないまま、マージリクエストはオープン状態となります。
1. マージリクエストに対して、プロジェクトの通常の承認ワークフローが行われます。

ベータ期間中、GitLabは重大度が最も高い検出結果から、一度に3件の脆弱性を処理します。

## エージェントによる破壊的変更の解決を有効にする {#enable-agentic-breaking-change-resolution}

バージョンアップによって、破壊的変更に起因するパイプラインの失敗が発生した場合、GitLab Duoは、その破壊的変更の自動解決を試みることができます。この機能は依存関係のバージョンアップ機能とは別で、専用の切替があります。

前提条件: 

- プロジェクトで[GitLab Duo](../../../user/gitlab_duo/_index.md)が利用できる必要があります。
- プロジェクトのルートネームスペースで`enable_dependency_bump_breaking_changes`[機能フラグ](../../../administration/feature_flags/_index.md)が有効になっている必要があります。

エージェントによる破壊的変更の解決を有効にするには、[プロジェクトAPI](../../../api/projects.md#update-a-project)を使用して、プロジェクトの`duo_dependency_bump_breaking_changes_enabled`を`true`に設定します。

## スケジューラーの並行処理を設定する {#configure-scheduler-concurrency}

管理者は、Sidekiqフリート全体で同時に実行される自動修正スケジューラージョブの数を制限できます。上限を設定するには、`security_update_scheduler_max_concurrency`[アプリケーション設定](../../../api/settings.md)を使用します。デフォルトは`30`で、最大値は`200`です。スケジューリングを一時停止するには、値を`0`に設定します。

## サポートされているパッケージマネージャー {#supported-package-managers}

依存関係スキャンの自動修正は、次のパッケージマネージャーをサポートしています:

| 言語                | パッケージマネージャー                     | ファイル                                                                          |
| ----------------------- | ------------------------------------ | ------------------------------------------------------------------------------ |
| Ruby                    | Bundler                             | `Gemfile`、`Gemfile.lock`                                                      |
| Java                    | Maven                               | `pom.xml`                                                                      |
| Java                    | Gradle                              | `build.gradle`、`build.gradle.kts`                                             |
| Python                  | Pip、pipenv、poetry、setuptools、uv | `requirements.txt`、`Pipfile`、`pyproject.toml`、`setup.py`、`uv.lock`         |
| JavaScript / TypeScript | NPM、yarn、pnpm、bun                | `package.json`、`package-lock.json`、`yarn.lock`、`pnpm-lock.yaml`、`bun.lock` |

追加のエコシステムのサポートは、[エピック19244](https://gitlab.com/groups/gitlab-org/-/work_items/19244)で提案されています。

## 既知の問題 {#known-issues}

ベータ期間中:

- クールダウン期間: 後から不具合や悪意があることが判明するバージョンを修正先とするリスクを軽減するため、GitLabでは過去7日以内にリリースされた修正バージョンを提案しません。
- バージョンの更新スコープ: パッチバージョンおよびマイナーバージョンへの更新のみが提案されます。エージェントによる破壊的変更の解決が有効になっていない限り、破壊的変更が発生する可能性が高いメジャーバージョンへのアップグレードは試行されません。
- パイプライン実行ごとに1つの脆弱性: 各パイプライン実行では、利用可能な修正がある1件の脆弱性が対象になります。複数の修正を1件のマージリクエストにまとめる機能は、[エピック19244](https://gitlab.com/groups/gitlab-org/-/work_items/19244)で提案されています。
- 利用可能な修正がない場合: 脆弱性に対して破壊的変更を伴わない修正バージョンが存在しない場合、その検出結果に対するマージリクエストは作成されません。
