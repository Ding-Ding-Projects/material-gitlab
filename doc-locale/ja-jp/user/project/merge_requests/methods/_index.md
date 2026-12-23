---
stage: Create
group: Source Code
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: プロジェクトのマージ方法によって、マージ前にコミットをスカッシュするかどうか、および作業のマージ時にマージコミットが作成されるかどうかが決まります。
title: マージ方法
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

プロジェクトに選択したマージ方法によって、マージリクエストの変更を既存のブランチにマージする方法が決まります。

このページの例では、コミットA、C、Eを含む`main`ブランチと、コミットB、Dを含む`feature`ブランチを想定しています。

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
gitGraph
   accTitle: Diagram of a merge
   accDescr: A Git graph of five commits on two branches, which will be expanded on in other graphs in this page.
   commit id: "A"
   branch feature
   commit id: "B"
   commit id: "D"
   checkout main
   commit id: "C"
   commit id: "E"
```

## プロジェクトのマージ方法を設定する {#configure-a-projects-merge-method}

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトを見つけます。
1. 左側のサイドバーで、**設定** > **マージリクエスト**を選択します。
1. 次のオプションから、目的の**マージ方法**を選択します。
   - マージコミット
   - 半線形履歴によるマージコミット
   - 早送りマージ
1. **マージ時のコミットのスカッシュ**で、コミットを処理するデフォルトの動作を選択します。
   - **許可しない**: スカッシュは実行されず、ユーザーは動作を変更できません。
   - **許可**: スカッシュはデフォルトでオフになっていますが、ユーザーは動作を変更できます。
   - **推奨**: スカッシュはデフォルトでオンになっていますが、ユーザーは動作を変更できます。
   - **必須**: スカッシュは常に実行され、ユーザーはこの動作を変更できません。
1. **変更を保存**を選択します。

## マージコミット {#merge-commit}

デフォルトでは、ブランチが`main`にマージされると、GitLabはマージコミットを作成します。コミットが[マージ時にスカッシュ](../squash_and_merge.md)されるかどうかに関係なく、個別のマージコミットが常に作成されます。この方法では、スカッシュコミットとマージコミットの両方が`main`ブランチに追加される可能性があります。

以下の各図は、**マージコミット**を使用した場合に、`feature`ブランチが`main`にどのようにマージされるかを示しています。いずれも、`git merge --no-ff <feature>`を実行し、GitLab UIで**マージ方法**として`Merge commit`を選択する場合と同等です:

- フィーチャーブランチを**マージコミット**でマージすると、`main`ブランチは次のようになります:

  ```mermaid
  %%{init: { 'gitGraph': {'logLevel': 'debug', 'showBranches': true, 'showCommitLabel':true,'mainBranchName': 'main', 'fontFamily': 'GitLab Sans'}} }%%
  gitGraph
     accTitle: Diagram of a merge commit
     accDescr: A Git graph showing how merge commits are created in GitLab when a feature branch is merged.
     commit id: "A"
     branch feature
     commit id: "B"
     commit id: "D"
     checkout main
     commit id: "C"
     commit id: "E"
     merge feature
  ```

- これに対し、スカッシュマージでは、`feature`ブランチのすべてのコミットの仮想コピーであるスカッシュコミットが作成されます。元のコミット（BおよびD）は`feature`ブランチで変更されずに残り、スカッシュされたブランチをマージするためのマージコミットが`main`ブランチに作成されます:

  ```mermaid
  %%{init: { 'gitGraph': {'showBranches': true, 'showCommitLabel':true,'mainBranchName': 'main', 'fontFamily': 'GitLab Sans'}} }%%
  gitGraph
     accTitle: Diagram of a squash merge
     accDescr: A Git graph showing repository and branch structure after a squash commit is added to the main branch.
     commit id:"A"
     branch feature
     checkout main
     commit id:"C"
     checkout feature
     commit id:"B"
     commit id:"D"
     checkout main
     commit id:"E"
     branch "B+D"
     commit id: "B+D"
     checkout main
     merge "B+D"
  ```

スカッシュマージのグラフは、GitLab UIの次の設定と同等です:

- **マージ方法**: マージコミット。
- **マージ時のコミットのスカッシュ**は、次のいずれかに設定する必要があります:
  - 必須。
  - 許可または推奨。また、マージリクエストでスカッシュを選択する必要があります。

このスカッシュマージのグラフは、次のコマンドとも同等です:

  ```shell
  git checkout `git merge-base feature main`
  git merge --squash feature
  git commit --no-edit
  SOURCE_SHA=`git rev-parse HEAD`
  git checkout main
  git merge --no-ff $SOURCE_SHA
  ```

スカッシュマージ後も、長期間使用するソースブランチで作業を続けた場合、以降のマージリクエストには、すでにマージされたコミットや、ソースブランチがターゲットブランチよりも遅れていることを示す警告が表示されることがあります。詳細については、[長期間使用するブランチの動作](../squash_and_merge.md#long-running-branch-behavior)を参照してください。

## 半線形履歴によるマージコミット {#merge-commit-with-semi-linear-history}

マージするたびにマージコミットが作成されます。ただし、そのブランチをマージできるのは、早送りマージが可能な場合に限られます。これにより、マージリクエストのビルドが成功した場合、マージ後のターゲットブランチのビルドも成功することが保証されます。このマージ方法を使用して生成されたコミットグラフの例を示します:

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
gitGraph
  accTitle: Diagram of a merge commit with semi-linear history
  accDescr: Shows the flow of commits when a branch merges with a merge commit and semi-linear history.
  commit id: "Init"
  branch mr-branch-1
  commit id: "B"
  commit id: "C"
  checkout main
  merge mr-branch-1
  branch mr-branch-2
  commit id: "D"
  commit id: "E"
  checkout main
  merge mr-branch-2
  commit id: "F"
  branch squash-mr
  commit id: "Squashed commits"
  checkout main
  merge squash-mr
```

マージ方法として`Merge commit with semi-linear history`が選択されたマージリクエストのページでは、早送りマージが可能な場合にのみ、マージリクエストを受け入れることができます。早送りマージが不可能な場合は、リベースのオプションがユーザーに表示されます。[（半）線形マージ法でのリベース](#rebasing-in-semi-linear-merge-methods)を参照してください。

この方法は、**マージコミット**と同じGitコマンドを使用する場合と同等です。ただし、ソースブランチがターゲットブランチ（`main`など）の最新ではないバージョンに基づいている場合は、ソースブランチをリベースする必要があります。このマージ方法では、各ブランチがどこで分岐し、どこでマージされたかを確認できる状態を維持しながら、よりクリーンな履歴を作成できます。

## 早送りマージ {#fast-forward-merge}

ワークフローのポリシーによっては、マージコミットのないクリーンなコミット履歴が求められる場合があります。そのような場合には、早送りマージが適しています。早送りマージリクエストを使用すると、マージコミットを作成せずに直線的なGit履歴を維持できます。

早送りマージは、ターゲットブランチ（`main`など）が、ソースブランチの基点コミットから分岐していない場合にのみ可能です。ターゲットブランチにソースブランチに含まれない新しいコミットがある場合は、先にソースブランチをリベースする必要があります。

早送りマージ（[`--ff-only`](https://git-scm.com/docs/git-merge#git-merge---ff-only)）の設定が有効になっている場合、ブランチが早送り可能な場合にのみマージが許可されます。早送りマージができない場合は、リベースを行うオプションが提示されます。詳細については、[（半）線形マージ法でのリベース](#rebasing-in-semi-linear-merge-methods)を参照してください。

### スカッシュなし {#without-squashing}

スカッシュが無効な場合、ソースブランチからのすべてのコミットは、個別のコミット履歴を維持したまま、直接ターゲットブランチに追加されます。

マージ前は、`main`がコミットAを指し、`feature`にコミットB、C、Dが含まれています:

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
gitGraph
  accTitle: Branch state before fast-forward merge
  accDescr: Shows main branch at commit A, with feature branch containing commits B, C, and D.
  commit id: "A (main)"
  branch feature
  commit id: "B"
  commit id: "C"
  commit id: "D"
```

早送りマージ後、`main`はコミットDを指すようになり、フィーチャーブランチのすべてのコミットが含まれます:

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
gitGraph
  accTitle: Result after fast-forward merge without squashing
  accDescr: Shows linear history with all individual commits B, C, and D now on main branch.
  commit id: "A"
  commit id: "B"
  commit id: "C"
  commit id: "D (main)"
```

この方法は、`git merge --ff-only <source-branch>`と同等です。

### スカッシュあり {#with-squashing}

スカッシュが有効になっている場合、ソースブランチのすべてのコミットが最初に1つのコミットにまとめられ、その後ターゲットブランチに早送りされます。

マージ前は、`main`がコミットAを指し、`feature`にコミットB、C、Dが含まれています:

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
gitGraph
  accTitle: Branch state before fast-forward merge with squashing
  accDescr: Shows main branch at commit A, with feature branch containing commits B, C, and D.
  commit id: "A (main)"
  branch feature
  commit id: "B"
  commit id: "C"
  commit id: "D"
```

スカッシュを伴う早送りマージ後、`main`にはB、C、Dのすべての変更を含む1つのコミットが含まれるようになります:

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
gitGraph
  accTitle: Result after fast-forward merge with squashing
  accDescr: Shows linear history with commits B, C, and D combined into one squashed commit on main branch.
  commit id: "A"
  commit id: "B+C+D (main)"
```

この方法は、`git merge --squash <source-branch>`を実行してから`git commit`を実行する場合と同等です。

## （半）線形マージ法でのリベース {#rebasing-in-semi-linear-merge-methods}

これらのマージ方法では、ソースブランチがターゲットブランチで最新の状態になっている場合にのみマージできます。

- 半線形履歴によるマージコミット。
- 早送りマージ。

早送りマージは不可能でも、コンフリクトなしでリベースできる場合、GitLabでは次の方法を使用できます:

- [`/rebase`クイックアクション](../conflicts.md#rebase)。
- ユーザーインターフェースで**リベース**を選択するオプション。

次の両方の条件に該当する場合、早送りマージの前に、ソースブランチをローカルでリベースする必要があります。

- ターゲットブランチがソースブランチよりも先行している。
- コンフリクトなしでリベースできない。

スカッシュ自体はリベースと同等と見なせる場合がありますが、スカッシュの前にリベースが必要になることがあります。

### マージ前の自動リベース {#automatic-rebase-before-merge}

{{< history >}}

- GitLab 18.0で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/183928)され、[機能フラグ](../../../../administration/feature_flags/_index.md) `rebase_on_merge_automatic`という名前です。デフォルトでは無効になっています。
- GitLab 18.11の[GitLab.comで有効](https://gitlab.com/gitlab-org/gitlab/-/work_items/524048)になりました。
- 機能フラグ`rebase_on_merge_automatic`はGitLab 19.0で[削除](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/231406)されました。
- GitLab 19.2で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/243879)になりました。

{{< /history >}}

**半線形履歴によるマージコミット**または**早送りマージ**を使用する場合、マージ前の自動リベースをオンにできます。この設定をオンにすると、ソースブランチがターゲットブランチよりも遅れている場合、GitLabはマージ時にソースブランチをターゲットブランチ上に自動的にリベースします。マージ前に手動でリベースしたり、リベースの完了を待ったりする必要はありません。

サーバー側でリベースすると、コミットからGPG署名が削除されます。プロジェクトで署名済みコミットが必要な場合は、自動リベースが適切かどうかを検討してください。

自動リベースでは次の処理が行われます:

- 元のソースブランチを変更せずに、サーバー側でソースブランチをリベースします。
- ターゲットブランチを早送りして、リベースされたコミットを含めます。
- リベース後の結果に対してCI/CDパイプラインを再実行しません。
- マージコンフリクトなしでリベースを完了できる必要があります。

> [!note]
> 自動リベース後にCI/CDパイプラインが再度実行されないため、マージされた結果が前回のパイプライン実行とは異なる場合があります。マージ前にリベースされた結果を検証するには、[マージトレイン](../../../../ci/pipelines/merge_trains.md)を使用してください。

#### マージ前の自動リベースを有効にする {#turn-on-automatic-rebase-before-merge}

前提条件: 

- プロジェクトのメンテナーまたはオーナーロールが必要です。
- プロジェクトの[マージ方法](#configure-a-projects-merge-method)が、**半線形履歴によるマージコミット**または**早送りマージ**に設定されている。

自動リベースをオンにするには:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトを見つけます。
1. 左側のサイドバーで、**設定** > **マージリクエスト**を選択します。
1. **マージ方法**セクションで、**マージ前の自動リベースを有効にする**を選択します。
1. **変更を保存**を選択します。

### CI/CDパイプラインなしでリベース {#rebase-without-cicd-pipeline}

CI/CDパイプラインをトリガーせずにマージリクエストのブランチをリベースするには、マージリクエストのレポートセクションから**パイプラインなしのリベース**を選択します。

このオプションには次の条件があります:

- 早送りマージは不可能でも、コンフリクトなしでリベースできる場合に使用できます。
- **パイプラインが完了している**オプションが有効になっている場合は使用できません。

CI/CDパイプラインを実行せずにリベースすると、頻繁なリベースが必要な半線形ワークフローのプロジェクトでリソースを節約できます。

## 関連トピック {#related-topics}

- [スカッシュとマージ](../squash_and_merge.md)
