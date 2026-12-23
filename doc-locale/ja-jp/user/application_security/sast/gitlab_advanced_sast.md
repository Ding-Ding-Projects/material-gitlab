---
stage: Application Security Testing
group: Static Analysis
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: GitLab高度なSASTは、クロスファイル、クロスファンクションのテイント解析を使用して、複雑な脆弱性を高い精度で検出します。
title: GitLab高度なSAST
---

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 17.1でPythonの[実験的機能](../../../policy/development_stages_support.md)として導入されました。
- 17.2でGoとJavaのサポートが追加されました。
- GitLab 17.2で実験的機能からベータ版に[変更](https://gitlab.com/gitlab-org/gitlab/-/issues/461859)されました。
- 17.3でJavaScript、TypeScript、C#のサポートが追加されました。
- GitLab 17.3で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/474094)になりました。
- GitLab 17.4でJava Server Pages（JSP）のサポートが追加されました。
- GitLab 18.1でPHPのサポートが[追加](https://gitlab.com/groups/gitlab-org/-/epics/14273)されました。
- GitLab 18.6でC/C++のサポートが[追加](https://gitlab.com/groups/gitlab-org/-/work_items/14271)されました。
- GitLab 19.3でSwiftとObjective-Cのサポートが[ベータ版](../../../policy/development_stages_support.md#beta)として[追加](https://gitlab.com/groups/gitlab-org/-/work_items/16318)されました。

{{< /history >}}

GitLab高度なSASTは、従来のSASTよりも誤検出が少なく、クロスファンクションおよびクロスファイルのテイント解析を使用して複雑な脆弱性を検出する、静的アプリケーションセキュリティテスト（SAST）アナライザーです。

GitLab高度なSASTは、オプトイン機能です。GitLab高度なSASTを有効にすると、定義済みのルールセットを使用して、サポートされている言語のすべてのファイルがスキャンされます。一方、SASTアナライザーは引き続きその他のファイルをスキャンします。両方のアナライザーを並行して実行できます。SASTとGitLab高度なSASTは完全に同等ではありません。各アナライザーは、もう一方では検出されない脆弱性を検出することがあります。両方のアナライザーが同じ脆弱性を検出した場合、自動化された[移行プロセス](#transitioning-from-semgrep-to-gitlab-advanced-sast)によって検出結果の重複が排除されます。

GitLab高度なSASTは、標準のSemgrepベースのSASTアナライザーよりも詳細な分析を行います。この包括的なアプローチにより、精度が向上し、誤検出を減らすことができますが、より多くのコンピューティングリソースが必要となり、スキャン時間も長くなります。

<i class="fa-youtube-play" aria-hidden="true"></i>概要については、[GitLab高度なSAST: を参照してください: Accelerating Vulnerability Resolution](https://youtu.be/xDa1MHOcyn8)を参照してください。
<!-- Video published on 2025-09-19 -->

製品ツアーについては、[GitLab高度なSAST製品ツアー](https://gitlab.navattic.com/advanced-sast)をご覧ください。

## 機能 {#features}

| 機能                                                                      | SAST                                                                                                                                      | 高度なSAST                                                                                                                               |
|------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------|
| 分析の深さ                                                            | 複雑な脆弱性を検出する機能が制限されています。分析は単一のファイル、および単一の関数（限定的な例外はあります）に限定されます。 | クロスファイル、クロスファンクションのテイント解析を使用して、複雑な脆弱性を検出します。                                                            |
| 精度                                                                     | コンテキストが限られているため、誤検出の結果が生じる可能性が高くなります。                                                                      | クロスファイル、クロスファンクションのテイント解析を使用して、真に悪用可能な脆弱性に焦点を当てることで、誤検出の結果を減らします。      |
| 修正ガイダンス                                                         | 脆弱性の検出結果は行番号で特定されます。                                                                                     | 詳細な[コードフロービュー](#code-flow)には、脆弱性がプログラム内をどのように流れるかが表示されるため、より迅速に修正できます。 |
| GitLab Duo脆弱性の説明と脆弱性の修正に対応 | はい。                                                                                                                                      | はい。                                                                                                                                        |
| 言語カバレッジ                                                            | [より広範にカバーします](_index.md#supported-languages-and-frameworks)。                                                                           | [より限定的です](#supported-languages)。                                                                                                       |

## GitLab高度なSASTを有効にする {#turn-on-gitlab-advanced-sast}

プロジェクトでGitLab高度なSASTを有効にするには、次の手順に従います。

前提条件: 

- プロジェクトのメンテナーまたはオーナーロールが必要です。
- 標準のSASTアナライザーを有効にします。詳細については、[SASTの前提条件](_index.md#getting-started)を参照してください。
- GitLab Self-Managedの場合は、サポートされているGitLabバージョンを使用してください: 
  - 最小バージョン: GitLab 17.1以降
  - 推奨バージョン: GitLab 17.4以降（コードフロービュー、脆弱性の重複排除、更新されたテンプレートが含まれます）
  - テンプレートの互換性: 
    - 安定版テンプレート: GitLab 17.3以降
    - 最新テンプレート: GitLab 17.2以降
    - 同じプロジェクトで[安定版テンプレートと最新テンプレート](../detect/security_configuration.md#template-editions)を混在させないでください

GitLab高度なSASTを有効にする:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトを見つけます。
1. **ビルド** > **パイプライン**エディタに移動します。
1. `.gitlab-ci.yml`ファイルを作成または編集します。
1. 適切な変数を追加して、高度なSASTを有効にします:

   - C/C++以外のサポートされているすべての言語の場合: `GITLAB_ADVANCED_SAST_ENABLED: 'true'`

   - C/C++の場合: `GITLAB_ADVANCED_SAST_CPP_ENABLED: 'true'`

1. **検証**タブを選択し、**パイプラインの検証**を選択します。

   **シミュレーションが正常に完了しました**というメッセージは、ファイルが有効であることを裏付けています。
1. **編集**タブを選択します。
1. フィールドに入力します。
1. **これらの変更で新しいマージリクエストを開始**チェックボックスをオンにし、**変更をコミットする**を選択します。
1. 標準のワークフローに従ってフィールドに入力し、**マージリクエストの作成**を選択します。
1. 標準のワークフローに従ってマージリクエストをレビューおよび編集し、**マージ**を選択します。

この時点で、GitLab高度なSASTがパイプラインで有効になっています。パイプラインが実行されると、サポートされているソースコードの脆弱性がスキャンされます。対応するジョブがパイプラインの`test`ステージに表示されます。

これらのステップを完了すると、次のことができるようになります:

- [脆弱性の結果](#vulnerability-results)を評価する方法について詳しく確認する。
- [スキャンパフォーマンスのヒント](#improve-scanning-performance)を確認する。
- [他のプロジェクトへのロールアウト](#roll-out)を計画する。

## 脆弱性の結果 {#vulnerability-results}

GitLab高度なSASTの脆弱性には、セキュリティの問題を評価および修正するのに役立つ詳細情報が含まれています。各脆弱性には、以下が表示されます:

- 説明: 脆弱性の原因、潜在的な影響、推奨される修正手順について説明しています。
- ステータス: 脆弱性がトリアージされたか、解決されたかを示します。
- 重大度: 影響に基づいて6つのレベルに分類されます。[重大度レベルの詳細はこちらをご覧ください](../vulnerabilities/severities.md)。
- 場所: 問題が検出されたファイル名と行番号を示します。ファイルパスを選択すると、対応する行がコードビューで開きます。
- コードフロー: ユーザー入力（ソース）から脆弱性のあるコード行までデータがたどるパス。
- スキャナー: 脆弱性を検出したアナライザーを示します。
- 識別子: CWE識別子など、脆弱性の分類に使用される参照情報と、その脆弱性を検出したルールのIDのリスト。

SAST脆弱性には、検出された脆弱性の主要なCWE識別子に従って名前が付けられています。SASTカバレッジの詳細については、[SASTルール](rules.md)を参照してください。

### 結果の表示 {#view-results}

前提条件: 

- プロジェクトのメンテナーまたはオーナーロールが必要です。

パイプラインで脆弱性を表示するには:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトを見つけます。
1. 左側のサイドバーで、**ビルド** > **パイプライン**を選択します。
1. パイプラインを選択します。
1. **セキュリティ**タブを選択します。
1. 結果をダウンロードするか、詳細を表示する脆弱性を選択します（Ultimateのみ）。

#### コードフロー {#code-flow}

{{< history >}}

- GitLab 17.3で、[いくつかの機能フラグ](../../../administration/feature_flags/_index.md)とともに導入されました。デフォルトでは有効になっています。
- GitLab 17.7のGitLab Self-ManagedおよびGitLab Dedicatedで有効になりました。
- GitLab 17.7で一般提供になりました。すべての機能フラグが削除されました。

{{< /history >}}

特定の種類の脆弱性について、GitLab高度なSASTはコードフロー情報を提供します。脆弱性のコードフローとは、ユーザー入力（ソース）から脆弱なコード行（シンク）まで、すべての代入、操作、サニタイズを経てデータがたどるパスです。この情報は、脆弱性のコンテキスト、影響、およびリスクを理解して評価するのに役立ちます。コードフロー情報は、ソースからシンクまでトレースすることで検出された脆弱性で利用できます。対象となる脆弱性には、以下が含まれます。

- SQLインジェクション
- コマンドインジェクション
- クロスサイトスクリプティング（XSS）
- パストラバーサル

コードフロー情報は、**データフロー**タブに表示され、次の情報が含まれます:

- ソースからシンクまでのステップ。
- コードスニペットを含む、関連ファイル。

![検索語を提供するリクエストパラメータから、それを実行するデータベースクエリへのSQLインジェクションのデータフロー](img/code_flow_view_v19_3.png)

## サポートされている言語 {#supported-languages}

{{< history >}}

- GitLab 18.6でC#バージョンのサポートが[10.0から13.0に引き上げられました](https://gitlab.com/gitlab-org/gitlab/-/issues/570499)。
- DartのサポートはGitLab 19.4で[追加](https://gitlab.com/gitlab-org/gitlab/-/issues/630101)され、[ベータ](../../../policy/development_stages_support.md#beta)版として提供されています。
- ScalaのサポートはGitLab 19.4で[追加](https://gitlab.com/gitlab-org/gitlab/-/issues/630101)され、[ベータ](../../../policy/development_stages_support.md#beta)版として提供されています。
- KotlinのサポートはGitLab 19.4で[追加](https://gitlab.com/gitlab-org/gitlab/-/issues/630101)され、[ベータ](../../../policy/development_stages_support.md#beta)版として提供されています。
- RustのサポートはGitLab 19.5で[追加](https://gitlab.com/gitlab-org/gitlab/-/issues/630101)され、[ベータ](../../../policy/development_stages_support.md#beta)版として提供されています。

{{< /history >}}

GitLab高度なSASTは、次の言語をサポートしています:

- C#（13.0まで）
- C/C++
- Dart（ベータ版）
- Go
- Java（Java Server Pages（JSP）を含む）
- JavaScript、TypeScript
- Kotlin（ベータ版）
- Objective-C（ベータ版）
- PHP
- Python
- Ruby
- Rust（ベータ版）
- Scala（ベータ版）
- Swift（ベータ版）

GitLab 高度なSAST CPPでは、コンパイルデータベースを含む追加の設定が必要です。詳細については、[C/C++の設定](advanced_sast_cpp.md)を参照してください。C/C++プロジェクトでは、GitLab高度なSAST CPPとSemgrepの両方が、それぞれ異なるルールセットを使用して実行されます。

Dart、Kotlin、Objective-C、Rust、Scala、Swiftのサポートは[ベータ版](../../../policy/development_stages_support.md#beta)です。GitLab高度なSASTが有効で、リポジトリにこれらのいずれかの言語のファイルが含まれている場合、分析は別のCI/CDジョブ`gitlab-advanced-sast-ext`として実行されます。追加の変数は必要ありません。SwiftとObjective-Cについては、[SwiftとObjective-Cの設定](advanced_sast_swift_objc.md)を参照してください。

Kotlin、Objective-C、Scala、Swiftでは、`semgrep-sast`も実行されます。Semgrepですでに報告される脆弱性については`gitlab-advanced-sast-ext`がSemgrepの処理を優先するため、同じ脆弱性クラスが重複して報告されることはありません。Kotlinでは、CWE-89、CWE-78、CWE-22、CWE-79、CWE-327、CWE-295が対象です。Swiftでは、Keychainのアクセシビリティチェック（CWE-922）が対象です。この動作を変更またはオフにするには、`GITLAB_ADVANCED_SAST_EXT_DEDUP_LANGUAGES`を使用します。DartとRustでは、SASTテンプレートが`.dart`または`.rs`ファイルを`semgrep-sast`にルーティングしないため、このジョブは実行されません。

### PHPの既知の問題 {#php-known-issues}

PHPコードを分析する際、GitLab高度なSASTには次の既知の問題があります:

- 動的なファイルインクルード: ファイルパスに変数を使用する動的なファイルインクルードステートメント（`include`、`include_once`、`require`、`require_once`）は、このリリースではサポートされていません。クロスファイル分析では、静的なファイルインクルードパスのみがサポートされます。[イシュー527341](https://gitlab.com/gitlab-org/gitlab/-/issues/527341)を参照してください。
- 大文字小文字の区別: PHPでは関数名、クラス名、メソッド名の大文字と小文字が区別されませんが、クロスファイル分析では、この性質が完全にはサポートされていません。[イシュー526528](https://gitlab.com/gitlab-org/gitlab/-/issues/526528)を参照してください。

## スキャンパフォーマンスを向上させる {#improve-scanning-performance}

GitLab高度なSASTのスキャンパフォーマンスは、主にコードカバレッジとRunnerリソースによって決まります。GitLab高度なSASTのスキャンパフォーマンスを向上させるには、コードカバレッジとRunnerリソースを調整できます。

### スキャンパフォーマンスを診断する {#diagnose-scan-performance}

設定を変更する前に、どこで時間がかかっているのかを特定します。GitLab高度なSASTでは、各スキャンについて、スキャン時間がどこに費やされているかを示す2つのタイミングアーティファクトを生成できます。これらのアーティファクトはデフォルトではアップロードされません。

これらを収集するには、`.gitlab-ci.yml`ファイルで、ジョブの既存の`artifacts`設定に次のパスを追加します:

```yaml
gitlab-advanced-sast:
  artifacts:
    paths:
      - '**/scan_metrics.csv'
      - '**/lightz_times.json'
    when: always
```

このジョブの`artifacts`をすでにオーバーライドしている場合（たとえば、増分スキャンのため）、これらのパスを既存の`artifacts.paths`リストに追加します。2つ目の`gitlab-advanced-sast`ブロックを追加すると、SASTレポートなど、その他のアーティファクトが失われる可能性があります。

`scan_metrics.csv`と`lightz_times.json`には、各ルールとファイルのタイミング情報が含まれています。この情報を使用して、どのルールとファイルのスキャンに最も時間がかかっているかを見つけることができます。`scan_metrics.csv`は、タイミング列でスプレッドシート内でソート可能です。`lightz_times.json`には、GitLabサポートが解釈を支援できる各ファイルのより詳細なタイミングが含まれています。アナライザーがこれらのアーティファクトを生成するのは、ジョブが正常に完了した場合のみです。タイムアウトしたジョブでは生成されません。ジョブがタイムアウトする場合は、まずジョブの[`timeout`](../../../ci/yaml/_index.md#timeout)を延長してスキャンを完了できるようにしてから、アーティファクトを収集します。

最も時間がかかっているルールとファイルを特定したら、[パスを除外](#exclude-paths)するか、[特定のルールを無効](customize_rulesets.md#disable-specific-default-gitlab-advanced-sast-rules)にすることができます。

### コードカバレッジを調整する {#tune-code-coverage}

コードカバレッジとは、コードベースのうち分析される範囲を指します。GitLab高度なSASTは、定義済みのルールセットを使用して、サポートされている言語のすべてのファイルをスキャンします。SemgrepベースのSASTアナライザーは、これらのファイルをスキャンしません。自動化された[移行プロセス](#transitioning-from-semgrep-to-gitlab-advanced-sast)により、両方のアナライザーが同じ脆弱性を検出した場合に、重複する検出結果が削除されます。

必要に応じて、ソースからシンクまでの完全なパスが特定されていない[未検証の脆弱性を報告](#report-unverified-vulnerabilities)できます。

デフォルトでは、GitLab高度なSASTはリポジトリ全体をスキャンします。次の方法でコードカバレッジを調整できます:

- リポジトリのパスを除外し、分析するコードの量を減らします。
- インラインコメントを使用して個々の行を除外し、特定の検出結果を抑制します。
- 差分ベーススキャンを有効にして、マージリクエストで変更されたファイル（およびその依存ファイル）のみを分析します。
- 増分スキャンを有効にします。以前のスキャン結果がキャッシュされるため、コンピューティング負荷を軽減できます。

差分ベーススキャンと増分スキャンは、個別に使用することも組み合わせて使用することもでき、スキャンパフォーマンスを向上させることができます。

差分ベーススキャン: マージリクエストに関連付けられたパイプライン（マージリクエストパイプライン、またはマージリクエストに関連付けられたブランチパイプライン）では、変更されたファイルとその依存ファイルのみをスキャンします。完全なカバレッジと引き換えに、スキャンを高速化します。

増分スキャン: 以前のスキャン結果をキャッシュし、後続のパイプラインで再利用します。すべてのファイルを対象としたカバレッジを維持しながら、スキャン時間を短縮します。すべてのパイプラインで利用可能です。

| 構成                     | マージリクエストに関連付けられたパイプライン              | その他すべてのパイプライン                  |
|-----------------------------------|-------------------------------------------------|--------------------------------------|
| 最適化なし                   | 標準。すべてのファイルをスキャン、キャッシュなし。            | 標準。すべてのファイルをスキャン、キャッシュなし。 |
| 増分スキャンのみ         | 高速。キャッシュを使用してすべてのファイルをスキャンします。               | 高速。キャッシュを使用してすべてのファイルをスキャンします。    |
| 差分ベーススキャンのみ          | より高速。変更されたファイルのみをスキャン、キャッシュなし。     | 標準。すべてのファイルをスキャン、キャッシュなし。 |
| 差分ベース + 増分スキャン | 最速。キャッシュを使用して、変更されたファイルのみをスキャンします。   | 高速。キャッシュを使用してすべてのファイルをスキャンします。    |

#### パスを除外する {#exclude-paths}

スキャン時間を短縮するには、脆弱性が含まれている可能性が低いパスをGitLab高度なSASTのスキャン対象から除外します。

パスを除外する場合は、脆弱性を見逃さないよう、対象を慎重に選択してください。変更は段階的に行い、パスを除外するたびにスキャン時間への影響をテストします。

GitLab高度なSASTでは、テスト、`node_modules`、`vendor`、ビルド出力など、多くの一般的なパスがデフォルトで除外されます。デフォルトではカバーされない、プロジェクト固有の追加パスには、`SAST_EXCLUDED_PATHS`を使用します。

次のものを含むパスを除外することを検討してください:

- データベースマイグレーション
- 単体テスト
- `node_modules/`などの依存関係
- ビルドファイル
- 設定情報
- 静的アセット
- テストデータ
- Infrastructure as Code

除外候補を特定するには、リポジトリ内のファイルタイプの分布を一覧表示します:

```shell
git ls-files | grep -o '\.[^.]*$' | sort | uniq -c | sort -nr
```

バンドルされたUI依存関係は、一般的な除外候補です。たとえば、`swagger-ui`または`swagger-ui-dist/`ディレクトリを除外すると、バンドルされたファイルによって増加していたスキャン時間を短縮できます。ワイルドカードパターン`**/*.min.js`を使用すると、圧縮済みのコンテンツも除外できます。

前提条件: 

- プロジェクトのメンテナーまたはオーナーロールが必要です。

パスを除外するには:

- [`SAST_EXCLUDED_PATHS`](_index.md#vulnerability-filters) CI/CD変数に除外するパスをリストします。

除外を追加したら、検出結果の数を以前のフルスキャンと比較します。数が減少した場合、実際のコードが含まれるパスを除外した可能性があります。各パターンによって何が除外されたかを確認し、必要に応じて除外範囲を絞り込みます。

検出結果の数と、除外されたファイル数は直接対応しません。合計数ではなく、変更によってどのパスが影響を受けたかに基づいて判断してください。また、負荷が高い場合は各ファイルに対してタイムアウト（`GITLAB_ADVANCED_SAST_RULE_TIMEOUT`）に達したルールがスキップされることがあるため、実行ごとに多少のばらつきが生じることがあります。特定の除外パスに関連して検出結果の数が継続的に減少する場合は、カバレッジが狭くなっている可能性が高くなります。

#### 行を除外する {#exclude-lines}

特定の行の検出結果を抑制するには、ソースコードに`gitlab-advanced-sast-exclude`をコメントとして追加します。このタグでは大文字と小文字は区別されず、`#`、`//`、`--`など、任意のコメント構文で使用できます。

コメントは、検出結果がある行と同じ行、またはその直前の行に配置します:

```python
# Suppress all findings on the next line (previous-line comment):
# gitlab-advanced-sast-exclude
result = db.execute(query)

# Suppress all findings inline:
result = db.execute(query)  # gitlab-advanced-sast-exclude
```

特定のルールによる検出結果のみを抑制するには、`:`または`=`に続けて、1つ以上のルールIDをカンマ区切りで追加します:

```python
# gitlab-advanced-sast-exclude: rule-id-1, rule-id-2
result = db.execute(query)
```

ルールIDを指定しない場合、その行のすべての検出結果が抑制されます。

#### 差分ベーススキャン {#diff-based-scanning}

{{< history >}}

- GitLab 18.5で`vulnerability_partial_scans`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/groups/gitlab-org/-/epics/16790)されました。デフォルトでは無効になっています。
- GitLab 18.5の[GitLab.com、GitLab Self-Managed、GitLab Dedicatedで有効](https://gitlab.com/gitlab-org/gitlab/-/issues/552051)になりました。
- GitLab 18.6で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/552051)になりました。機能フラグ`vulnerability_partial_scans`は削除されました。

{{< /history >}}

差分ベーススキャンは、マージリクエストで変更されたファイルとその依存ファイルのみを分析します。この対象を絞ったアプローチにより、スキャン時間が短縮され、開発中に迅速なフィードバックが得られます。

完全なカバレッジを確保するために、マージリクエストがマージされた後、デフォルトブランチでフルスキャンが実行されます。

差分ベーススキャンは、次の条件下では、マージリクエストパイプラインとブランチパイプラインの両方でサポートされています。

- マージリクエストパイプライン: GitLab高度なSASTが[マージリクエストパイプライン](../detect/security_configuration.md#use-security-scanning-tools-with-merge-request-pipelines)で実行されるように設定されている場合、差分ベーススキャンが実行されます。
- ブランチパイプライン: ブランチに関連付けられているオープンなマージリクエストが1つだけ存在する場合、差分ベーススキャンが実行されます。マージリクエストがない場合、または複数ある場合は、ブランチをどのコミットと比較すべきかを判断できないため、フルスキャンにフォールバックします。

差分ベーススキャンが有効な場合:

- マージリクエストで変更または追加されたファイルと、その依存ファイルのみがスキャンされます。
- ジョブログには、`Running differential scan`という出力が含まれます。（非アクティブの場合、出力は`Running
  full scan`。）
- マージリクエストのセキュリティスキャンレポートでは、専用の**差分ベース**タブに関連するスキャンの検出結果が表示されます。
- パイプラインセキュリティタブでは、**部分的なSASTレポート**というラベルのアラートによって、一部の検出結果のみが含まれていることが示されます。

差分ベーススキャンには、次の既知の問題があります:

- 偽陰性と陽性: 差分ベーススキャンでは、スキャン対象ファイルの完全な呼び出しグラフをキャプチャできない場合があり、脆弱性を見逃したり（検出漏れ）、解決済みの脆弱性が再度検出されたり（誤検出）する可能性があります。このトレードオフにより、スキャン時間が短縮され、開発中に迅速なフィードバックが得られます。包括的なカバレッジのために、デフォルトブランチでは常にフルスキャンが実行されます。
- C/C++ ヘッダーファイルカバレッジ: 差分ベーススキャンは、C/C++ヘッダーファイルを完全にはサポートしていません。ヘッダーファイルとソースファイルの両方にまたがる脆弱性は検出できますが、ヘッダーファイルにのみ存在する脆弱性は検出されない場合があります。
- 修正された脆弱性は報告されません: 誤解を招く結果を避けるため、差分ベーススキャンでは修正済みの脆弱性が除外されます。ファイルの一部のみが分析されるため、完全な呼び出しグラフは利用できず、脆弱性が修正されたかどうかを確認することはできません。マージ後は、デフォルトブランチで常にフルスキャンが実行され、そこで修正済みの脆弱性が報告されます。そのため、差分ベーススキャンで生じる可能性のあるカバレッジの不足は、デフォルトブランチへのマージ時に自動的に実行されるフルスキャンによって補われ、包括的なカバレッジが確保されます。この多層的なアプローチにより、開発中の迅速なフィードバックループと、コードが本番環境に到達する前の徹底的なセキュリティ分析のバランスが取れます。

##### 差分ベーススキャンを有効にする {#turn-on-diff-based-scanning}

前提条件: 

- プロジェクトのメンテナーまたはオーナーのロール。

マージリクエストパイプラインで差分ベーススキャンを有効にするには:

- プロジェクトの`.gitlab-ci.yml`ファイルで`ADVANCED_SAST_PARTIAL_SCAN` CI/CD変数を`differential`に設定します。

##### 依存する側のファイル {#dependent-files}

変更されたファイル以外に存在するクロスファイル脆弱性を見逃さないようにするため、差分ベーススキャンでは、変更されたファイルに直接依存するファイルもスキャン対象に含まれます。これにより、高速スキャンを維持しながら検出漏れを減らせますが、依存関係のチェーンが深い場合は、不正確な結果が生成される可能性があります。

次のファイルがスキャン対象に含まれます:

- 変更されたファイル（マージリクエストで変更または追加されたファイル）
- 依存する側のファイル（変更ファイルをインポートするファイル）

この設計により、変更された関数から、その関数をインポートする呼び出し元へ汚染されたデータが移動する場合など、クロスファイルのデータフローを検出しやすくなります。

変更されたファイルがインポートするファイルは、通常、変更されたコードの動作やデータフローに影響しないため、スキャンされません。

たとえば、ファイルBを変更するマージリクエストについて考えてみましょう:

- ファイルAがファイルBをインポートする場合、ファイルAとファイルBがスキャンされます。
- ファイルBがファイルCをインポートする場合、ファイルBのみがスキャンされます。

#### 増分スキャン {#incremental-scanning}

{{< history >}}

- GitLab 18.11で[導入](https://gitlab.com/groups/gitlab-org/-/work_items/15545)されました。

{{< /history >}}

増分スキャンは、パイプラインの実行間でテイントシグネチャの分析結果をキャッシュします。後続のスキャンでは、変更されていないコードは再分析することなくキャッシュされたシグネチャを再利用する一方、変更されたコードや新しいコードは完全に分析します。これにより、コミット間でほとんどのファイルが変更されない大規模なコードベースで、スキャン時間を短縮できます。

増分スキャンは次のように機能します:

1. 最初のスキャン（コールドラン）: アナライザーは完全な分析を実行し、テイントシグネチャのキャッシュを作成します。キャッシュはCIアーティファクト（`ts-cache.sqlite.gz`）として保存されます。
1. 後続のスキャン（ウォームラン）: アナライザーは、キャッシュアーティファクトを含む成功したパイプラインを以前のコミットから検索します。見つかった場合はキャッシュをフェッチし、変更されていない部分の分析結果を再利用します。スキャンの完了後、更新されたキャッシュを新しいアーティファクトとして保存します。

アナライザーがキャッシュを取得できない場合はフルスキャンが実行されるため、スキャン時間は短縮されません。この状況は、次の場合に発生することがあります:

- キャッシュアーティファクトを含む以前のパイプラインがまだ存在しない（初回実行時など）。
- キャッシュアーティファクトの有効期限が切れているか、`GITLAB_ADV_SAST_INCR_SCAN_SEARCH_PERIOD`の範囲外にある。
- `GITLAB_ADV_SAST_INCR_SCAN_CUSTOM_JOB_NAME`を設定せずにジョブの名前を変更した。
- キャッシュがアーティファクトのサイズ制限を超えている。

増分スキャンでスキャン時間が短縮されない場合は、ジョブログで次の文字列から始まる行を確認してください。コロンの後に記載されている理由を確認します:

```plaintext
Failed to retrieve cache, continuing without cache:
```

##### キャッシュの無効化 {#cache-invalidation}

キャッシュは、精度を確保しつつ再利用を最大化するために無効化されます:

部分的な無効化: 影響を受けるエントリのみが再計算され、キャッシュの残りの部分は再利用されます:

- 新規または変更されたファイル: ファイルが追加、変更、削除、または名前変更された場合、キャッシュされたシグネチャが無効化され、次回のスキャンで再計算されます。
- 新規または変更されたルール: 検出ルールが追加または変更された場合、その特定のルールのみがコードベースに対して再計算されます。

完全な無効化: キャッシュ全体が再構築されます:

- エンジン変更: エンジンレベルの変更により既存のキャッシュとの互換性がなくなった場合、フルスキャンを実行して新しいキャッシュが自動的に生成されます。

##### 増分スキャンを有効にする {#turn-on-incremental-scanning}

増分スキャンを有効にするには:

- プロジェクトの`.gitlab-ci.yml`ファイルで、`GITLAB_ADV_SAST_INCR_SCAN` CI/CD変数を`true`に設定します:

  ```yaml
  gitlab-advanced-sast:
    variables:
      GITLAB_ADV_SAST_INCR_SCAN: "true"
  ```

##### キャッシュの保持期間を設定する {#configure-cache-retention}

SAST CI/CDテンプレートでは、キャッシュアーティファクトの有効期限がデフォルトで3日間に設定されています。`GITLAB_ADV_SAST_INCR_SCAN_SEARCH_PERIOD`変数は、アナライザーがキャッシュアーティファクトをどれだけ遡って検索するかを制御します（デフォルト: `3 days`）。

これら2つの値は対応させる必要があります。検索期間はアーティファクトの有効期限を超えてはなりません。超えた場合、アナライザーは既に期限切れのアーティファクトを検索してしまう可能性があります。

両方の値をカスタマイズするには、`artifacts:expire_in`をオーバーライドし、検索期間の変数を設定します:

```yaml
gitlab-advanced-sast:
  variables:
    GITLAB_ADV_SAST_INCR_SCAN: "true"
    GITLAB_ADV_SAST_INCR_SCAN_SEARCH_PERIOD: "7 days"
  artifacts:
    paths:
      - gl-sast-report.json
      - ts-cache.sqlite.gz
    expire_in: 7 days
```

検索期間には、数値の後に`d`、`day`、または`days`を付けた形式を指定できます（例: `7 days`、`14d`）。

##### カスタムジョブ名を設定する {#configure-custom-job-name}

アナライザーは、CI/CDジョブ名を使用して、どのジョブのアーティファクトにキャッシュが含まれているかを特定します。`gitlab-advanced-sast`ジョブの名前を変更した場合、`GITLAB_ADV_SAST_INCR_SCAN_CUSTOM_JOB_NAME`をカスタム名に設定して、キャッシュルックアップが正しいジョブを見つけられるようにします:

```yaml
my-custom-sast-job:
  variables:
    GITLAB_ADV_SAST_INCR_SCAN: "true"
    GITLAB_ADV_SAST_INCR_SCAN_CUSTOM_JOB_NAME: "my-custom-sast-job"
```

##### キャッシュのサイズ制限 {#cache-size-limits}

キャッシュは圧縮されたCI/CDアーティファクトとして保存されます。次のアーティファクトのサイズ制限が適用されます:

- GitLab.com: アーティファクトの最大サイズは1 GBです。
- GitLab Self-Managed: アーティファクトの最大サイズはデフォルトで100 MBです。管理者は、[CI/CD設定](../../../administration/cicd/limits.md#maximum-artifacts-size)でこの制限を調整できます。

##### 外部オブジェクトストレージにキャッシュを保存する {#store-cache-in-external-object-storage}

増分スキャンのキャッシュは、CI/CDアーティファクトストレージの代わりに外部オブジェクトストレージに保存することもできます。アーティファクトストレージの制限が問題となる場合や、キャッシュのライフサイクルを個別に管理したい場合は、この保存方法を使用します。AWS S3がサポートされています。

認証には[OpenID Connect（OIDC）](../../../ci/cloud_services/_index.md)を使用し、クラウドプロバイダーとの間で有効期間の短いトークンを交換します。有効期間の長い認証情報をCI/CD変数として保存する必要はありません。

前提条件: 

- S3バケット。
- GitLab用に設定された[IAM OIDC Identity Provider](../../../ci/cloud_services/aws/_index.md)。
- バケットに対する次の権限を持つIAMロール:
  - `s3:GetObject`
  - `s3:PutObject`
  - `s3:HeadObject`
- IAMロールの信頼ポリシーでは、アクセスを必要とするプロジェクトまたはグループにスコープを限定する必要があります（例: グループ内のすべてのプロジェクトを対象とする`project_path:myorg/*`）。

キャッシュをS3に保存するには:

1. `.gitlab-ci.yml`に次の設定を追加します:

   ```yaml
   gitlab-advanced-sast:
     id_tokens:
       GITLAB_ADV_SAST_INCR_SCAN_OIDC_TOKEN:
         aud: https://gitlab.com
     variables:
       GITLAB_ADV_SAST_INCR_SCAN: "true"
       GITLAB_ADV_SAST_INCR_SCAN_STORAGE: "s3"
       GITLAB_ADV_SAST_INCR_SCAN_S3_BUCKET: "advanced-sast-cache"
       GITLAB_ADV_SAST_INCR_SCAN_S3_REGION: "us-east-1"
       GITLAB_ADV_SAST_INCR_SCAN_S3_ROLE_ARN: "arn:aws:iam::<account-id>:role/<role-name>"
   ```

1. GitLab Self-ManagedまたはGitLab Dedicatedの場合は、`aud: https://gitlab.com`をGitLabインスタンスのURLに置き換えます。
1. キャッシュオブジェクトが自動的に期限切れになるように、[S3ライフサイクルポリシー](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lifecycle-mgmt.html)を設定します。

   有効期限は`GITLAB_ADV_SAST_INCR_SCAN_SEARCH_PERIOD`の値（デフォルト: 3日間）と対応させて、古いキャッシュファイルが保持されないようにする必要があります。

キャッシュはS3の`<project-path>/<commit-sha>/ts-cache.sqlite.gz`に保存されます。アナライザーは、アーティファクトベースのキャッシュと同様に、親コミットを遡って最新のキャッシュを検索します。

### 未検証の脆弱性を報告する {#report-unverified-vulnerabilities}

{{< details >}}

- ステータス: ベータ版

{{< /details >}}

{{< history >}}

- GitLab 18.11で[導入](https://gitlab.com/groups/gitlab-org/-/epics/15649)された[ベータ](../../../policy/development_stages_support.md#beta)として。

{{< /history >}}

GitLab高度なSASTは、テイント解析を使用して、信頼できないソースから脆弱性のあるシンクへのデータフローをトレースします。デフォルトでは、アナライザーは完全なパスをトレースできる場合にのみ脆弱性を報告し、カバレッジよりも精度を優先します。潜在的なデータフローをより多く検出するために、未検証の脆弱性の報告を有効にすることもできます。この機能は、完全なデータフローのパスを特定できない場合でも検出結果を報告します。これによりカバレッジが向上する一方、誤検出の数も増加する可能性があります。

未検証の脆弱性の報告を有効にすると、テイントフローの一部が検出されたものの、ソースからシンクまでのパスを完全には検証できなかった場合にも、アナライザーが検出結果を報告します。このような脆弱性の検出に至らなかった検出結果は、リスクのあるコードを悪用可能になる前に特定し、事前に修正するのに役立ちます。未検証の検出結果は、セキュリティ重大度が中以上のルールに対してのみ報告されます。

未検証の検出結果は、完全に検証された脆弱性とは次の点で明確に区別されます:

- パイプラインの**セキュリティ**タブでは、脆弱性の説明に**（未検証）**というプレフィックスが付加されます。
- **脆弱性レポート**でも、未検証の検出結果には同様のプレフィックスが付加されます。
- **データフロー**タブでは、未検証の脆弱性にはソースノードがありません。フローの最初のノードは**トレースエントリーポイント**となり、部分的なトレースの開始位置を示します。

#### 未検証の脆弱性の報告を有効にする {#turn-on-unverified-vulnerability-reporting}

スキャン結果に未検証の検出結果を含めるには、`.gitlab-ci.yml`ファイルで`REPORT_UNVERIFIED_VULNS` CI/CD変数に真と評価される値を設定します:

```yaml
gitlab-advanced-sast:
  variables:
    REPORT_UNVERIFIED_VULNS: "true"
```

> [!warning]
> 未検証の脆弱性の報告を有効にすると、アナライザーによって生成される検出結果の数が大幅に増加する可能性があります。これらの検出結果は脆弱性データベースに保存されるため、トリアージの作業負荷やレポート作成など、脆弱性管理ワークフローに影響を与える可能性があります。

### Runnerリソースを調整する {#tune-runner-resources}

Runnerリソースはスキャン時間に直接影響します。GitLab高度なSASTはデフォルトでチェックを並列実行するため、複数のCPUコアと、コアあたり最低4 GBのメモリが必要です。Runnerリソースは自動的に検出されますが、必要に応じて一部の設定を調整できます。

アナライザーは、次の優先順位に従って利用可能なCPUとメモリを判断します:

1. GitLab SaaS Runnerのタグ（`CI_RUNNER_TAGS`）:
   - GitLabホストRunnerでは、アナライザーがRunnerのタグ（例: `saas-linux-large-amd64`）を読み取り、そのRunnerタイプに対応する既知のCPUとメモリの値を検索します。
1. コンテナリソース制限（`/sys/fs/cgroup/cpu.max`、`/sys/fs/cgroup/memory.max`）:
   - Self-Managed Runnerでは、アナライザーがLinux cgroupからコンテナのリソース制限を読み取ります。cgroupにはリソースの上限値のみが反映されます。リクエストはコンテナレベルでは強制されないため、影響しません。
1. CI/CD変数のオーバーライド（`ADVANCED_SAST_AVAILABLE_CPUS`、`ADVANCED_SAST_AVAILABLE_MEMORY`）:
   - これらの変数が設定されている場合、その値がステップ1または2で検出された値をオーバーライドします。

ステップ1と2で検出に失敗した場合、アナライザーはデフォルトで1コアと4 GBのメモリを使用します。

CPUとメモリの割り当てを確認するには、`gitlab-advanced-sast`ジョブログを表示し、GitLab高度なSASTのエントリを探します。例: 

```plaintext
[INFO] [GitLab Advanced SAST] [2026-03-30T02:38:09Z] ▶ Detected 2 CPU Cores
[INFO] [GitLab Advanced SAST] [2026-03-30T02:38:09Z] ▶ No Memory limit is detected
```

#### 推奨される開始点 {#recommended-starting-point}

スキャンに時間がかかる大規模なリポジトリの場合、まずは複数のCPUコアと、1コアあたり4 GBのメモリを確保します。その後、実際のスキャン時間に基づいて調整します。設定例については、[Runnerリソース設定を構成する](#configure-runner-resource-settings)を参照してください。最初のフルスキャンを完了できるように、ジョブの[`timeout`](../../../ci/yaml/_index.md#timeout)を十分に長く設定してください。

#### Runnerリソース設定を構成する {#configure-runner-resource-settings}

以下の状況では、CI/CD変数を使用してアナライザーのCPUおよびメモリの設定を手動で調整できます:

- Runnerにcgroup制限が設定されていない場合（ベアメタルサーバーや制約のないVMなど）。
- 検出された値がRunnerの実際のリソース容量と一致しない場合。
- アナライザーが使用するリソースを、利用可能なリソースよりも少なく制限したい場合。

GitLab高度なSASTのRunnerリソースを調整するには、次のCI/CD設定を使用します:

- `ADVANCED_SAST_AVAILABLE_CPUS` - アナライザーが利用できるCPUコア数を指定します。
- `ADVANCED_SAST_AVAILABLE_MEMORY` - アナライザーが利用できるメモリの総量を指定します。
- `MAX_UNVERIFIED_CORES` - 自動検出されるコア数の上限を設定します。
- `DISABLE_MULTI_CORE` - マルチコアスキャンを完全に無効にします。

Self-Managed Runnerの場合、[セキュリティスキャナーの設定](_index.md#security-scanner-configuration)で`--multi-core`フラグを使用して、`requested`コアの数を指定できます。

詳細については、[設定](#configuration)を参照してください。

プロジェクトに最適な設定を見つけるには、一度に1つの設定のみを変更し、スキャン時間を監視します。

次の例では、GitLab高度なSASTアナライザーが4つのCPUコアと16 GBのメモリを使用できます。4つのワーカーは、それぞれ4 GBのメモリを使用できます。

```yaml
include:
  - template: Jobs/SAST.gitlab-ci.yml

variables:
  GITLAB_ADVANCED_SAST_ENABLED: 'true'
  ADVANCED_SAST_AVAILABLE_CPUS: '4'
  ADVANCED_SAST_AVAILABLE_MEMORY: '16384'  # 16 GB for 4 cores
```

#### Runnerリソースの調整が反映されたことを確認する {#verify-runner-resource-tuning-took-effect}

`ADVANCED_SAST_AVAILABLE_CPUS`または`ADVANCED_SAST_AVAILABLE_MEMORY`を設定した後、`gitlab-advanced-sast`ジョブログで有効な値を確認します。ログには、検出されたCPUの値と、メモリが設定されている場合は検出されたメモリの値が報告されます。例: 

```plaintext
Detected 2 CPU Cores
Detected 8192 MB of Memory
```

実際に適用された値が要求した値よりも小さい場合:

1. Runnerの実際のCPUとメモリを確認します。アナライザーはオーバーライドの値をそのまま適用します。Runnerのリソース容量に合わせて上限を設けることはありません。実際のリソース容量を超える値を指定すると、スキャンが高速化されるのではなく、リソースの競合が発生します。GitLabホストRunnerについては、[ホストRunnerの仕様](../../../ci/runners/hosted_runners/linux.md)を参照してください。Self-Managed Runnerでは、Runnerホストで`nproc`とcgroupの制限を確認します。
1. 変数が[正しいスコープ](../../../ci/variables/_index.md#cicd-variable-precedence)で設定されており、他の設定によってオーバーライドされていないことを確認します。

デフォルトでは、アナライザーが使用するコア数の上限は、`MAX_UNVERIFIED_CORES`（デフォルトは`4`）より1つ少ない値になるため、3コアを使用します。この動作により、設定を変更していない場合でも、ジョブログに次のような行が表示されることがあります:

```plaintext
Detected 8 cores but using 3; set --multi-core or MAX_UNVERIFIED_CORES for more
```

より多くのコアを使用するには、`MAX_UNVERIFIED_CORES`の値を増やすか、`SAST_SCANNER_ALLOWED_CLI_OPTS`を通じて`--multi-core`で特定のコア数をリクエストします:

```yaml
variables:
  SAST_SCANNER_ALLOWED_CLI_OPTS: "--multi-core 6"
```

## 設定 {#configuration}

次の変数を使用して、GitLab高度なSASTの動作を調整できます:

| CI/CD変数                              | デフォルト                | 説明                                                                                                                                                                                     |
|---------------------------------------------|------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `GITLAB_ADVANCED_SAST_ENABLED`              | `false`                | CおよびC++を除く、サポートされているすべての言語でGitLab高度なSASTスキャンを有効にします。Dart、Kotlin、Objective-C、Rust、Scala、Swiftの分析は、別の`gitlab-advanced-sast-ext`ジョブとして実行されます。 |
| `GITLAB_ADVANCED_SAST_CPP_ENABLED`          | `false`                | 特にCおよびC++プロジェクトに対して、GitLab高度なSASTスキャンを有効にします。                                                                                                                       |
| `GITLAB_ADV_SAST_INCR_SCAN`                 | `false`                | [増分スキャン](#incremental-scanning)を有効にして、パイプラインの実行間でテイントシグネチャをキャッシュします。 |
| `GITLAB_ADVANCED_SAST_EXT_INCREMENTAL_ENABLED` | `true` | [増分スキャン](advanced_sast_swift_objc.md#incremental-scanning)がデフォルトで有効になっている`gitlab-advanced-sast-ext`アナライザー（Dart、Kotlin、Objective-C、Rust、Scala、Swift）にのみ適用されます。オフにするには`false`に設定します。これらの言語のファイルが含まれていないリポジトリには影響しません。その他の言語には、代わりに`GITLAB_ADV_SAST_INCR_SCAN`を使用します。 |
| `GITLAB_ADVANCED_SAST_EXT_DEDUP_LANGUAGES` | `kotlin,swift` | `gitlab-advanced-sast-ext`アナライザーにのみ適用されます。アナライザーがSemgrepが既に報告している脆弱性について`semgrep-sast`に委ねるベータ言語のカンマ区切りリスト。これにより、同じ脆弱性が2回報告されることはありません。Kotlinの場合: CWE-89、CWE-78、CWE-22、CWE-79、CWE-327、CWE-295。Swiftの場合: Keychainアクセシビリティチェック（CWE-922）。ベンチマークを実行する場合など、重複排除をオフにするには空の値を設定します。 |
| `ADVANCED_SAST_PARTIAL_SCAN`                | `false`                | `differential`に設定すると、GitLab高度なSASTの差分スキャンモードが有効になります。                                                                                                                    |
| `GITLAB_ADVANCED_SAST_RULE_TIMEOUT`         | `30`                   | ファイルおよびルールごとのタイムアウト時間（秒単位）。この時間を超えると、その分析はスキップされます。                                                                                                                  |
| `REPORT_UNVERIFIED_VULNS`                   | `false`                | スキャン結果に未検証の検出結果を含めます。有効にするには、`true`、`1`、または`True`に設定します。                                                                                                           |
| `GITLAB_ADV_SAST_INCR_SCAN_SEARCH_PERIOD`   | `3 days`               | キャッシュされたテイントシグネチャのアーティファクトを検索する際に、どれだけ過去に遡るかを指定します。サポート対象の形式: 数値の後に`d`、`day`、または`days`を付けた値です（例: `7 days`）。アーティファクトの有効期限を超えてはなりません。 |
| `GITLAB_ADV_SAST_INCR_SCAN_CUSTOM_JOB_NAME` | `gitlab-advanced-sast` | キャッシュアーティファクトの検索に使用するカスタムジョブ名。`gitlab-advanced-sast`ジョブの名前を変更した場合、この変数を設定します。                                                                                              |
| `GITLAB_ADV_SAST_INCR_SCAN_STORAGE`         | 未設定                | キャッシュの保存先となるストレージバックエンド。CI/CDアーティファクトの代わりにAWS S3にキャッシュを保存するには、`s3`に設定します。詳細については、[外部オブジェクトストレージにキャッシュを保存する](#store-cache-in-external-object-storage)を参照してください。           |
| `GITLAB_ADV_SAST_INCR_SCAN_S3_BUCKET`       | 未設定                | キャッシュの保存先となるS3バケット名。`GITLAB_ADV_SAST_INCR_SCAN_STORAGE`が`s3`の場合に必須です。                                                                                                   |
| `GITLAB_ADV_SAST_INCR_SCAN_S3_REGION`       | 未設定                | S3バケットのAWSリージョン。`GITLAB_ADV_SAST_INCR_SCAN_STORAGE`が`s3`の場合に必須です。                                                                                                        |
| `GITLAB_ADV_SAST_INCR_SCAN_S3_ROLE_ARN`     | 未設定                | OIDCを通じて引き受けるIAMロールのARN。`GITLAB_ADV_SAST_INCR_SCAN_STORAGE`が`s3`の場合は必須です。                                                                                              |

GitLab高度なSASTスキャンはデフォルトで無効になっています。上位レベル（グループなど）で有効になっているスキャンを明示的に無効にするには、`GITLAB_ADVANCED_SAST_ENABLED`（C/C++プロジェクトの場合は`GITLAB_ADVANCED_SAST_CPP_ENABLED`）を`false`に設定します。

## ロールアウトする {#roll-out}

1つのプロジェクトでGitLab高度なSASTの結果に確信が持てるようになったら、他のプロジェクトやグループにも展開します。GitLab高度なSASTを含む共通のCI/CD設定を作成し、対象のグループとプロジェクト全体に適用することをおすすめします。

詳細については、[セキュリティ設定](../detect/security_configuration.md)を参照してください。

## 脆弱性検出基準 {#vulnerability-detection-criteria}

GitLab高度なSASTは、テイント解析によるクロスファイル、クロスファンクションスキャンを使用して、ユーザー入力がプログラム内でどのように流れるかを追跡します。これにより、SQLインジェクションやクロスサイトスクリプティング（XSS）などのインジェクション脆弱性が、複数の関数やファイルにまたがる場合でも検出されるようになります。

アナライザーは、信頼できないユーザー入力がソースから、信頼できないデータによってセキュリティ脆弱性が発生する可能性のある場所まで伝播することを検証できた場合にのみ、テイント解析ベースの脆弱性を報告します。このアプローチは、十分な検証を行わずに脆弱性を報告する可能性のある他の製品と比較して、ノイズを最小限に抑えます。

検出では、HTTPリクエストから取得した値など、信頼境界を越える入力を重視します。一方、コマンドライン引数、環境変数、その他のプログラムの実行者が通常指定する入力は対象外です。

GitLabの高度な静的アプリケーションセキュリティテストが検出する脆弱性の種類の詳細については、[GitLab高度なSASTのCWEカバレッジ](advanced_sast_coverage.md)を参照してください。

## SemgrepからGitLab高度なSASTに移行する {#transitioning-from-semgrep-to-gitlab-advanced-sast}

SemgrepからGitLab高度なSASTに移行すると、自動移行プロセスにより、脆弱性が重複排除されます。このプロセスでは、以前にSemgrepで検出された脆弱性を、対応するGitLab高度なSASTの検出結果に関連付けます。一致するものが見つかった場合は、Semgrepの脆弱性を置き換えます。

デフォルトブランチで高度なSASTスキャンを有効にした後、スキャンが実行されて脆弱性が検出されると、次の条件に基づいて、既存のSemgrepの脆弱性を置き換える必要があるかどうかがチェックされます。

### 重複排除の条件 {#conditions-for-deduplication}

1. **識別子の一致**:
   - GitLab高度なSASTの脆弱性識別子（CWEとOWASPを除く）のうち、少なくとも1つが、既存のSemgrep脆弱性の**プライマリ識別子**と一致する必要があります。
   - プライマリ識別子は、[SASTレポート](_index.md#download-a-sast-report)の脆弱性の識別子配列に含まれる最初の識別子です。
   - たとえば、GitLab高度なSASTの脆弱性の識別子に`bandit.B506`が含まれており、Semgrepの脆弱性のプライマリ識別子も`bandit.B506`である場合、この条件を満たします。

1. **場所の一致**:
   - 脆弱性がコード内の**同じ場所**に関連付けられている必要があります。これは、[SASTレポート](_index.md#download-a-sast-report)内の脆弱性について、次のいずれかのフィールドを使用して判別されます:
     - trackingフィールド（存在する場合）
     - locationフィールド（trackingフィールドが存在しない場合）

### 脆弱性の変更 {#vulnerability-changes}

条件が満たされると、Semgrepの既存の脆弱性はGitLab高度なSASTの脆弱性に変換されます。この更新された脆弱性は、次の変更を加えて[脆弱性レポート](../vulnerability_report/_index.md)に表示されます。

- スキャナーの種類がSemgrepからGitLab高度なSASTに更新されます。
- GitLab高度なSASTの脆弱性に追加の識別子が含まれている場合、それらが既存の脆弱性に追加されます。
- 脆弱性のそれ以外の詳細は変更されません。

条件が満たされない場合、コード内の根本的な問題が修正されていても、既存のSemgrep脆弱性は脆弱性ダッシュボードに残り続けます。修正済みのこれらの脆弱性をGitLabで解決済みとしてマークするには、脆弱性ダッシュボードで手動で解決するか、Semgrepアナライザーを再実行する必要があります。

### 重複する脆弱性を修正する {#resolve-duplicate-vulnerabilities}

[重複排除の条件](#conditions-for-deduplication)が満たされない場合、Semgrepの脆弱性が重複して表示されることがあります。[脆弱性レポート](../vulnerability_report/_index.md)でこの問題を解決するには:

1. 高度なSASTスキャナーで[脆弱性をフィルタリング](../vulnerability_report/_index.md#filtering-vulnerabilities)し、[結果をCSV形式でエクスポート](../vulnerability_report/_index.md#export-details)します。
1. Semgrepスキャナーで[脆弱性をフィルタリング](../vulnerability_report/_index.md#filtering-vulnerabilities)します。ここに表示されるのは、重複排除されなかった脆弱性である可能性があります。
1. Semgrep脆弱性ごとに、エクスポートした高度なSASTの結果に対応する脆弱性があるかどうかを確認します。
1. 重複する脆弱性が存在する場合は、Semgrep脆弱性を適切に解決します。

## GitLab高度なSASTのLGPLライセンスコンポーネントのソースコードをリクエストする {#request-source-code-of-lgpl-licensed-components-in-gitlab-advanced-sast}

GitLab高度なSASTに含まれるLGPLライセンスコンポーネントのソースコードに関する情報をリクエストするには、[GitLabサポート](https://support.gitlab.com/)にお問い合わせください。

迅速な対応を確保するために、リクエストにGitLab高度なSASTアナライザーのバージョンを含めてください。

この機能はUltimateプランでのみ利用できるため、該当するレベルのサポートを受ける権利を持つ組織に紐付いている必要があります。
