---
stage: Application Security Testing
group: Security Insights
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: SARIFレポート
description: サードパーティのSARIFスキャナーの検出結果をGitLabの脆弱性管理に追加します。
---

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.11で`sarif_ingestion`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/452042)されました。デフォルトでは無効になっています。
- GitLab 19.1でデフォルトで有効になりました。

{{< /history >}}

> [!flag]
> この機能の利用は、機能フラグ`sarif_ingestion`によって制御されます。詳細については、履歴を参照してください。

サードパーティのSARIFレポートを使用して、任意の[SARIF 2.1.0](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html)スキャナーの検出結果をGitLabの脆弱性管理に追加します。CI/CDジョブでSARIFを生成するスキャナーを実行し、SARIFアーティファクトを追加します。GitLabはアーティファクトを解析および検証し、セキュリティ検出結果として追加します。

レポートを追加すると、検出結果はGitLabネイティブスキャナーの検出結果とともに、次のページに表示されます:

- パイプラインの**セキュリティ**タブ
- プロジェクトの脆弱性レポート
- セキュリティダッシュボード
- マージリクエストのセキュリティウィジェット
- セキュリティポリシー

サードパーティのSARIFレポートは、GitLabが提供する組み込みスキャナーを補完します。GitLabが標準では提供していないサードパーティのスキャナーを統合したり、すでに実行しているツールの検出結果を一元化したりするために使用します。

## SARIFレポートを追加する {#add-sarif-reports}

SARIFの検出結果をGitLabに追加するには:

前提条件: 

- プロジェクトのメンテナーまたはオーナーロールが必要です。
- SARIF 2.1.0ファイルを生成するCI/CDジョブ。

1. お使いの`.gitlab-ci.yml`ファイルで、スキャナーを実行し、そのSARIF出力を`artifacts:reports:sarif`アーティファクトとして保存するジョブを定義します。例: 

   ```yaml
   sarif_scan:
     image: <scanner-image>
     script:
       - <scanner-command> --output sarif.json
     artifacts:
       reports:
         sarif: sarif.json
   ```

1. 変更をコミットしてプッシュします。ジョブが完了すると、GitLabがSARIFファイルを解析します。
1. 追加された検出結果は、パイプラインの**セキュリティ**タブで確認できます。

CI/CDアーティファクトのリファレンスについては、[`artifacts:reports:sarif`](../../../ci/yaml/artifacts_reports.md#artifactsreportssarif)を参照してください。

## 割り当てられるレポートタイプ {#assigned-report-types}

GitLabは、各SARIF検出結果の場所と識別子に基づいて、検出結果に脆弱性レポートタイプを割り当てます。このタイプによって、検出結果が脆弱性レポートのどこに表示されるか、およびセキュリティポリシーとどう連動するかが決まります。

GitLabは、次のルールを順番に評価し、検出結果に最初に一致したタイプを割り当てます。

| ルール                                                                                         | 割り当てられるレポートタイプ |
|----------------------------------------------------------------------------------------------|----------------------|
| いずれかの識別子がCVEである。                                                                     | 依存関係スキャン  |
| いずれかの識別子がシークレット関連のCWEである。<sup>1</sup>                                         | シークレット検出     |
| デフォルト（どのルールにも一致しない）                                                          | SAST                 |

**補足説明:**

1. 以下のCWEはシークレット関連です:

   - [CWE-798（ハードコードされた認証情報）](https://cwe.mitre.org/data/definitions/798.html)。
   - [CWE-259（ハードコードされたパスワード）](https://cwe.mitre.org/data/definitions/259.html)。
   - [CWE-321（ハードコードされた暗号キー）](https://cwe.mitre.org/data/definitions/321.html)。
   - [CWE-522（保護が不十分な認証情報）](https://cwe.mitre.org/data/definitions/522.html)。
   - [CWE-312（機密情報のプレーンテキスト保存）](https://cwe.mitre.org/data/definitions/312.html)。
   - [CWE-319（機密情報のプレーンテキスト送信）](https://cwe.mitre.org/data/definitions/319.html)。
   - [CWE-256（パスワードのプレーンテキスト保存）](https://cwe.mitre.org/data/definitions/256.html)。
   - [CWE-257（復元可能な形式でのパスワード保存）](https://cwe.mitre.org/data/definitions/257.html)。
   - [CWE-540（ソースコードへの機密情報の混入）](https://cwe.mitre.org/data/definitions/540.html)。

GitLabは、結果とそのルール内の3つのソースから、次の順序で識別子を読み取ります:

1. エントリが`CVE-YYYY-N`または`CWE-N`の形式に一致する場合の`result.ruleId`。
1. エントリが`cwe:N`、`cwe-N`、`cve:YYYY-N`、または`cve-YYYY-N`の形式に一致する場合の`rule.properties.tags[]`。
1. 関係の`target.toolComponent.name`が`CWE`である場合の`rule.relationships[]`。

> [!note]
> CVEまたはサポート対象のCWE識別子がない検出結果には、SASTが割り当てられます。GitLabが割り当てるタイプを変更するには、一致するCVEまたはCWE識別子を出力するようにスキャナーを設定します。

## SARIFフィールドマッピング {#sarif-field-mapping}

GitLabは、次のルールに従って、SARIFフィールドをGitLabで対応するフィールドに割り当てます。

| GitLabのフィールド          | SARIFのソース                                                                          | 必須    | 備考                                                                                                                                         |
|-----------------------|---------------------------------------------------------------------------------------|-------------|-----------------------------------------------------------------------------------------------------------------------------------------------|
| 重大度              | [重大度の判定](#severity-resolution)を参照                                       | {{< no >}}  | 重大度フィールドが設定されていない場合、デフォルトで`medium`になります。                                                                                           |
| プライマリ識別子    | `result.ruleId`を、`run.tool.driver.rules[].id`内の対応する値と照合 | {{< yes >}} | `ruleId`がない検出結果は追加されません。                                                                                                    |
| セカンダリ識別子 | `rule.properties.tags[]`および`rule.relationships[]`                                   | {{< no >}}  | レポートタイプを割り当てるために使用されます。                                                                                                               |
| 場所              | `result.locations[0].physicalLocation`                                                | {{< yes >}} | 物理的な場所がない検出結果は追加されません。                                                                                           |
| スキャナー名          | `run.tool.driver.name`                                                                | {{< yes >}} | [有効なSARIF](https://docs.oasis-open.org/sarif/sarif/v2.1.0/errata01/os/sarif-v2.1.0-errata01-os-complete.html#_Toc141790791)に必須です |
| スキャナーのベンダー        | `run.tool.driver.organization`、次に`run.tool.driver.informationUri`                 | {{< no >}}  | 最初の空でない値が使用されます                                                                                                                 |
| スキャナーのバージョン       | `run.tool.driver.version`、次に`run.tool.driver.semanticVersion`                     | {{< no >}}  | 最初の空でない値が使用されます                                                                                                                 |
| 抑制           | `result.suppressions[]`                                                               | {{< no >}}  | すべての抑制のステータスが`underReview`または`rejected`である場合を除き、抑制された結果はスキップされます。                                                       |

## 重大度の判定 {#severity-resolution}

GitLabは、次のフィールドを優先順位順に確認することで、SARIF検出結果の重大度を判定します。値が設定されている最初のフィールドが使用されます。

1. `result.rank`。`0.0`から`100.0`までの浮動小数点数。
1. `rule.properties.security-severity`。`0.0`から`10.0`までの浮動小数点数。分類する前に、値に10を掛けます。
1. `result.properties.security-severity`。`0.0`から`10.0`までの浮動小数点数。分類する前に、値に10を掛けます。
1. `result.level`。
1. `rule.defaultConfiguration.level`。
1. 他に一致するものがない場合、`medium`がデフォルトとして使用されます。

`result.rank`または`security-severity`の数値スコアは、次の範囲に基づいて重大度に割り当てられます:

| スコア（0-100） | 重大度 |
|---------------|----------|
| `0.0`-`9.9`   | 情報     |
| `10.0`-`39.9` | 低      |
| `40.0`-`69.9` | 中程度   |
| `70.0`-`89.9` | 高い     |
| `90.0`-`100`  | Critical |

SARIFの`level`値は次のようにマッピングされます:

| `level`   | 重大度 |
|-----------|----------|
| `error`   | 高い     |
| `warning` | 中程度   |
| `note`    | 低      |
| `none`    | 情報     |

> [!note]
> GitLabは`level: error`を重大ではなく高に割り当てます。Criticalな検出結果をレポートするには、`result.rank`を`90`以上に設定するか、`security-severity`を`9.0`以上に設定します。

## 取り込み時の動作 {#ingestion-behavior}

SARIFファイルの形式が正しくても、一部の結果を追加できない場合、GitLabは処理できなかった結果の割合に基づいて、スキャン全体をどのように処理するかを決定します。

| ドロップ率     | 動作                                                | レポートされる内容           |
|---------------|---------------------------------------------------------|------------------------|
| 0%            | すべての検出結果が取り込まれます。                              | メッセージなし。            |
| 1％～50％     | 有効な検出結果が取り込まれます。                        | ドロップ件数を含む警告。 |
| 50％超 | スキャン全体が失敗します。レポート内の検出結果は取り込まれません。 | ドロップ件数を含むエラー。   |

次のいずれかに該当する場合、GitLabは結果を処理できません:

- `ruleId`が不足しています。
- `physicalLocation`が不足しています。
- 検出結果の識別子の生成に使用される必須コンポーネントのいずれかがnil。
- 文字列フィールドが[文字数制限](#limits)を超えている。

ドロップ率は、ファイル内の各`run`単位ではなく、SARIFアーティファクト全体を対象として計算されます。すべての実行を通じて処理不能な結果の割合がしきい値を超えると、その取り込みフィードバックが、アーティファクトから生成されたすべてのレポートに適用されます。

スキーマ検証エラーやサポートされていないSARIFバージョンがある場合は、ドロップ率にかかわらず、レポート全体が拒否されます。

## 複数ツールのレポート {#multi-tool-reports}

SARIFファイルには複数のツール実行を含めることができ、それぞれに独自の`runs[]`エントリがあります。各実行について、GitLabは推定されたレポートタイプごとに検出結果をグループ化し、各グループに対して個別のスキャンレコードを作成します。1回の実行に複数の推定タイプの検出結果が含まれる場合、複数のスキャンレコードが作成されます。各スキャンでは、その実行の`tool.driver.name`がスキャナーとして使用されます。

複数実行のレポートを使用すると、複数のスキャナーの出力を単一のアーティファクトにまとめることができます。たとえば、1つのジョブで2つのスキャナーを実行し、2つの実行を含む単一のSARIFファイルを出力できます。

ファイルごとの実行数の制限については、[制限](#limits)を参照してください。

## 制限 {#limits}

| 制限                                  | デフォルト                                                       | 設定可能 |
|----------------------------------------|---------------------------------------------------------------|--------------|
| SARIFアーティファクトの最大サイズ            | 10 MB（`ci_max_artifact_size_sarif`）                          | {{< yes >}}  |
| SARIFファイルあたりの最大実行数            | 20                                                            | {{< no >}}   |
| 実行あたりの最大結果数                | 5,000                                                         | {{< no >}}   |
| 実行あたりの最大ルール数                  | 25,000                                                        | {{< no >}}   |
| ルールあたりの最大タグ数                  | 10                                                            | {{< no >}}   |
| `rule.name`の最大長             | 255文字                                                | {{< no >}}   |
| `shortDescription.text`の最大長 | 1,024文字                                              | {{< no >}}   |
| `fullDescription.text`の最大長  | 1,024文字。検出結果のタイトルとして使用される場合は255文字に切り詰められます。 | {{< no >}}   |
| `message.text`の最大長          | 1,024文字。検出結果のタイトルとして使用される場合は255文字に切り詰められます。 | {{< no >}}   |
| `helpUri`の最大長               | 2,048文字                                              | {{< no >}}   |
| サポートされるSARIFバージョン               | 2.1.0のみ                                                    | {{< no >}}   |

実行あたりの件数が制限を超えると、GitLabは先頭からN件のエントリを処理し、警告を記録します。結果に文字数制限を超える文字列フィールドがある場合、その結果全体がスキップされ、[ドロップ率](#ingestion-behavior)にカウントされます。

GitLab Self-Managedインスタンスでは、管理者が[インスタンスの制限](../../../administration/instance_limits.md)から、設定可能な制限を変更できます。

## 既知の問題 {#known-issues}

- SAST、依存関係スキャン、またはシークレット検出として割り当てられたSARIF検出結果と、対応するGitLabネイティブスキャナーの検出結果との間では、重複排除は行われません。詳細については、[イシュー592410](https://gitlab.com/gitlab-org/gitlab/-/issues/592410)を参照してください。
- SARIFの抑制によって検出結果を除外することはできますが、GitLabは抑制に基づいて脆弱性の却下を作成しません。検出結果を却下するには、脆弱性レポートを使用します。

## 関連トピック {#related-topics}

- [`artifacts:reports:sarif`](../../../ci/yaml/artifacts_reports.md#artifactsreportssarif)
- [パイプラインセキュリティレポート](security_scanning_results.md)
- [プロジェクト脆弱性レポート](../vulnerability_report/_index.md)
- [セキュリティポリシー](../policies/_index.md)
- [SARIF 2.1.0仕様](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html)
