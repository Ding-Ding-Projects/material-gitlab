---
stage: Software Supply Chain Security
group: Compliance
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: コンプライアンスフレームワーク
---

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

プロジェクトに特定のコンプライアンス要件があることや、追加の監視が必要であることを示すラベルである、コンプライアンスフレームワークを作成できます。

Ultimateプランでは、コンプライアンスフレームワークを適用したプロジェクトに対して、オプションで[コンプライアンスパイプライン設定](../compliance_pipelines.md)と[セキュリティポリシー](../../application_security/policies/enforcement/_index.md#scope)を強制できます。

コンプライアンスフレームワークはトップレベルグループで作成されます。プロジェクトを既存のトップレベルグループの外部に移動した場合、そのプロジェクトに適用されているフレームワークは削除されます。

各プロジェクトには、最大20個のコンプライアンスフレームワークを適用できます。

クリックスルーデモについては、[カスタムコンプライアンスフレームワーク](https://gitlab.navattic.com/custom-compliance)を参照してください。
<!-- Demo published on 2025-10-09 -->

## 前提条件 {#prerequisites}

- コンプライアンスフレームワークを作成、編集、削除するには、ユーザーが次のいずれかの要件を満たしている必要があります:
  - トップレベルグループのオーナーまたはセキュリティマネージャーのロールを持っている。
  - `admin_compliance_framework`[カスタム権限](../../custom_roles/abilities.md#compliance-management)を含む[カスタムロール](../../custom_roles/_index.md)が割り当てられている。
- プロジェクトにコンプライアンスフレームワークを追加したり、プロジェクトから削除したりするには、そのプロジェクトが属するグループにコンプライアンスフレームワークが存在している必要があります。

## テンプレートからコンプライアンスフレームワークを作成する {#create-a-compliance-framework-from-a-template}

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 19.0で[導入され](https://gitlab.com/groups/gitlab-org/-/work_items/16808)、`compliance_framework_templates`という名前の[フラグで](../../../administration/feature_flags/_index.md)。デフォルトでは無効になっています。
- GitLab 19.1で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/239045)になりました。機能フラグ`compliance_framework_templates`は削除されました。

{{< /history >}}

コンプライアンスフレームワークをゼロから作成する代わりに、定義済みのすぐに使用可能な（OOTB）テンプレートから作成できます。テンプレートには、一般的なコンプライアンス標準に準拠した要件とコントロールが事前に設定されているため、手動で設定することなく、すぐに利用を開始できます。

次のテンプレートが利用可能です:

| テンプレート | 説明 |
|----------|-------------|
| CIS CSC v8.1 | 基盤となる組織的なセキュリティコントロールを対象とする、Center for Internet Security Controls v8.1フレームワーク。 |
| CSA CCM v4 | クラウドセキュリティ保証のための、Cloud Security Alliance Cloud Controls Matrix v4フレームワーク。 |
| Cyber Essentials | 5つの主要な技術的コントロールを対象とし、英国政府が支援するCyber Essentialsスキーム。 |
| DORA | 金融セクターのICTリスク管理のための、Digital Operational Resilience Actフレームワーク。 |
| FedRAMP High | 米国連邦政府向けクラウドサービスのためのFedRAMPのHighベースライン。 |
| FedRAMP Low | 米国連邦政府向けクラウドサービスのためのFedRAMPのLowベースライン。 |
| FedRAMP Moderate | 米国連邦政府向けクラウドサービスのためのFedRAMPのModerateベースライン。 |
| IRAP Official | Australian Information Security Registered Assessors ProgramのOfficial分類フレームワーク。 |
| IRAP Protected | Australian Information Security Registered Assessors ProgramのProtected分類フレームワーク。 |
| IRAP Secret | Australian Information Security Registered Assessors ProgramのSecret分類フレームワーク。 |
| IRAP Top Secret | Australian Information Security Registered Assessors ProgramのTop Secret分類フレームワーク。 |
| ISMAP | 日本の政府情報システムのためのセキュリティ評価制度のフレームワーク。 |
| ISO 27001:2022 | 情報セキュリティ管理システムに関する国際規格。 |
| NIS 2 | 重要インフラストラクチャを対象とする、EU Network and Information Security Directive 2フレームワーク。 |
| NIST 800-171 Rev. 3 CMMC | NIST SP 800-171 Revision 3 Cybersecurity Maturity Model Certificationフレームワーク。 |
| NIST SP 800-218 | NIST Secure Software Development Framework (SSDF) v1.1。 |
| NIST 800-53 Revision 5 | 情報システム向けのNIST SP 800-53 Rev. 5セキュリティおよびプライバシーコントロール。 |
| SOC 2 | COSO原則に対応付けられた要件を持ち、脆弱性スキャン、アクセス制御、変更管理を対象とするシステムおよび組織管理2フレームワーク。 |
| TISAX | 自動車産業の情報セキュリティ要件に対応する、Trusted Information Security Assessment Exchangeフレームワーク。 |

### UIを使用してテンプレートからフレームワークを作成 {#create-a-framework-from-a-template-by-using-the-ui}

テンプレートからコンプライアンスフレームワークを作成するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**フレームワーク**タブを選択します。
1. **新規フレームワーク**を選択します。
1. **テンプレートから作成する**を選択します。
1. 利用可能なテンプレートを参照し、いずれかを選択して、その要件とコントロールをプレビューします。
1. オプション。**名前**、**説明**、または**色**を上書きして、フレームワークをカスタマイズします。
1. オプション。これをグループのデフォルトフレームワークにするには、**デフォルトとして設定**を選択します。
1. **フレームワークの作成**を選択します。

テンプレートに含まれるすべての要件とコントロールがあらかじめ入力された状態で、フレームワークが作成されます。その後、必要に応じてフレームワークを編集し、要件を追加、削除、または変更できます。

APIを使用して作成する方法については、[テンプレートからコンプライアンスフレームワークを作成する](../../../api/graphql/compliance_frameworks.md#create-a-compliance-framework-from-a-template)を参照してください。

## コンプライアンスフレームワークをインポートする {#import-a-compliance-framework}

{{< history >}}

- GitLab 17.11で[導入](https://gitlab.com/groups/gitlab-org/-/epics/16499)されました。

{{< /history >}}

この機能により、共有またはバックアップされたコンプライアンスフレームワークを使用できます。JSONファイルの名前は、既存のコンプライアンスフレームワークと同じ名前にすることはできません。

[Compliance Adherence Templates](https://gitlab.com/gitlab-org/software-supply-chain-security/compliance/engineering/compliance-adherence-templates)プロジェクトでは、JSONテンプレートのライブラリを利用できます。これらの定義済みテンプレートは、完全なフレームワークを提供します。手動で設定する必要がなく、すぐに利用を開始できます。

### 定義済みコンプライアンスフレームワークをインポートする {#import-a-predefined-compliance-framework}

構築済みのコンプライアンスフレームワークをインポートするには:

1. [Compliance Adherence Templates](https://gitlab.com/gitlab-org/software-supply-chain-security/compliance/engineering/compliance-adherence-templates)プロジェクトに移動します。
1. 利用可能なフレームワークテンプレートを参照し、目的のフレームワークのJSONファイルをダウンロードします。
1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**フレームワーク**タブを選択します。
1. **新規フレームワーク**を選択します。
1. **フレームワークのインポート**を選択します。
1. 表示されたダイアログで、ローカルシステムからJSONファイルを選択します。
1. インポートに成功すると、新しいコンプライアンスフレームワークがリストに表示されます。

これで、フレームワークをプロジェクトに適用する準備ができました。[プロジェクトにコンプライアンスフレームワークを適用する](#apply-a-compliance-framework-to-a-project)を参照してください。

### JSONファイルからコンプライアンスフレームワークをインポートする {#import-a-compliance-framework-from-a-json-file}

JSONテンプレートを使用してコンプライアンスフレームワークをインポートするには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**フレームワーク**タブを選択します。
1. **新規フレームワーク**を選択します。
1. **フレームワークのインポート**を選択します。
1. 表示されたダイアログで、ローカルシステムからJSONファイルを選択します。

インポートに成功すると、新しいコンプライアンスフレームワークがリストに表示されます。エラーがある場合は、修正できるように表示されます。

## コンプライアンスフレームワークを作成、編集、削除する {#create-edit-or-delete-a-compliance-framework}

コンプライアンスフレームワークレポートまたはコンプライアンスプロジェクトレポートを使用して、コンプライアンスフレームワークを作成、編集、削除できます。

コンプライアンスフレームワークレポートの使用方法の詳細については、以下を参照してください:

- [新しいコンプライアンスフレームワークを作成する](../compliance_center/compliance_frameworks_report.md#create-a-new-compliance-framework)。
- [コンプライアンスフレームワークを編集](../compliance_center/compliance_frameworks_report.md#edit-a-compliance-framework)。
- [コンプライアンスフレームワークを削除](../compliance_center/compliance_frameworks_report.md#delete-a-compliance-framework)。

コンプライアンスプロジェクトレポートの使用方法の詳細については、以下を参照してください:

- [新しいコンプライアンスフレームワークを作成する](../compliance_center/compliance_projects_report.md#create-a-new-compliance-framework)。
- [コンプライアンスフレームワークを編集](../compliance_center/compliance_projects_report.md#edit-a-compliance-framework)。
- [コンプライアンスフレームワークを削除](../compliance_center/compliance_projects_report.md#delete-a-compliance-framework)。サブグループとプロジェクトは、トップレベルグループで作成されたすべてのコンプライアンスフレームワークにアクセスできます。ただし、サブグループまたはプロジェクトからコンプライアンスフレームワークを作成、編集、削除することはできません。プロジェクトオーナーは、プロジェクトに適用するフレームワークを選択できます。

## プロジェクトにコンプライアンスフレームワークを適用する {#apply-a-compliance-framework-to-a-project}

{{< history >}}

- GitLab 17.3で、複数のコンプライアンスフレームワークの適用が[導入](https://gitlab.com/groups/gitlab-org/-/epics/13294)されました。
- GitLab 17.11で、コンプライアンスフレームワークを介してプロジェクトにコンプライアンスフレームワークを適用する機能が[導入](https://gitlab.com/groups/gitlab-org/-/epics/16747)されました。

{{< /history >}}

プロジェクトには複数のコンプライアンスフレームワークを適用できますが、個人のネームスペースにあるプロジェクトにはコンプライアンスフレームワークを適用できません。

プロジェクトにコンプライアンスフレームワークを適用するには、[コンプライアンスプロジェクトレポート](../compliance_center/compliance_projects_report.md#apply-a-compliance-framework-to-projects-in-a-group)からコンプライアンスフレームワークを適用します。

[GraphQL API](../../../api/graphql/reference/_index.md#mutationprojectupdatecomplianceframeworks)を使用して、1つまたは複数のコンプライアンスフレームワークをプロジェクトに適用できます。

GraphQLを使用してサブグループにコンプライアンスフレームワークを作成すると、ユーザーに適切な権限がある場合、フレームワークはルートの祖先に作成されます。この動作を推奨しないことを示すため、GitLab UIでは読み取り専用のビューが表示されます。

コンプライアンスフレームワークを介してプロジェクトにコンプライアンスフレームワークを適用するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**プロジェクト**タブを選択します。
1. コンプライアンスフレームワークにカーソルを合わせ、**フレームワークを編集**タブを選択します。
1. **プロジェクト**セクションを選択します。
1. リストからプロジェクトを選択します。
1. **フレームワークを更新**を選択します。

## デフォルトのコンプライアンスフレームワーク {#default-compliance-frameworks}

{{< history >}}

- GitLab 15.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/375036)されました。

{{< /history >}}

グループオーナーは、デフォルトのコンプライアンスフレームワークを設定できます。デフォルトフレームワークは、そのグループで新しく作成されたプロジェクト、およびインポートされたすべてのプロジェクトに適用されます。既存のプロジェクトに適用されているフレームワークには影響しません。デフォルトフレームワークは削除できません。

デフォルトに設定されたコンプライアンスフレームワークには、`default`ラベルが表示されます。

### コンプライアンスセンターを使用してデフォルトを設定および解除する {#set-and-remove-a-default-by-using-the-compliance-center}

[コンプライアンスプロジェクトレポート](../compliance_center/compliance_projects_report.md)からデフォルトに設定（またはデフォルトを解除）するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**プロジェクト**タブを選択します。
1. コンプライアンスフレームワークにカーソルを合わせ、**フレームワークを編集**タブを選択します。
1. **デフォルトとして設定**を選択します。
1. **変更を保存**を選択します。

[コンプライアンスフレームワークレポート](../compliance_center/compliance_frameworks_report.md)からデフォルトに設定（またはデフォルトを解除）するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**フレームワーク**タブを選択します。
1. コンプライアンスフレームワークにカーソルを合わせ、**フレームワークを編集**タブを選択します。
1. **デフォルトとして設定**を選択します。
1. **変更を保存**を選択します。

## プロジェクトからコンプライアンスフレームワークを削除 {#remove-a-compliance-framework-from-a-project}

グループ内の1つまたは複数のプロジェクトからコンプライアンスフレームワークを削除するには、[コンプライアンスプロジェクトレポート](../compliance_center/compliance_projects_report.md#remove-a-compliance-framework-from-projects-in-a-group)を介してコンプライアンスフレームワークを削除します。

## コンプライアンスフレームワークをJSONファイルとしてエクスポート {#export-a-compliance-framework-as-a-json-file}

{{< history >}}

- GitLab 17.11で[導入](https://gitlab.com/groups/gitlab-org/-/epics/16499)されました。

{{< /history >}}

この機能により、コンプライアンスフレームワークを共有したりバックアップしたりできます。

コンプライアンスセンターからコンプライアンスフレームワークをエクスポートするには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**フレームワーク**タブを選択します。
1. エクスポートするコンプライアンスフレームワークを見つけます。
1. 縦方向の省略記号（{{< icon name="ellipsis_v" >}}）を選択します。
1. **JSONファイルとしてエクスポート**を選択します。

JSONファイルがローカルシステムにダウンロードされます。

### JSONテンプレートの構造とスキーマ {#json-template-structure-and-schema}

コンプライアンスフレームワークのJSONテンプレートは、フレームワークのメタデータ、要件、および関連するコントロールを定義する特定のスキーマ構造に従います。この構造を理解すると、組織固有のコンプライアンスニーズに合わせて、カスタムテンプレートを作成したり、既存のテンプレートを変更したりできます。

#### フレームワークのプロパティ {#framework-properties}

各JSONテンプレートには、次のトップレベルプロパティが含まれています:

| プロパティ | タイプ | 必須 | 説明 |
|----------|------|----------|-------------|
| `name` | 文字列 | はい | コンプライアンスフレームワークの表示名。 |
| `description` | 文字列 | はい | フレームワークの目的に関する詳細な説明。 |
| `color` | 文字列 | はい | フレームワークの16進数カラーコード（例: `#1f75cb`）。 |
| `requirements` | 配列 | いいえ | コンプライアンスコントロールを定義する要件オブジェクトの配列。 |

#### 要件の構造 {#requirements-structure}

`requirements`配列内の各要件には、次のプロパティが含まれます:

| プロパティ | タイプ | 必須 | 説明 |
|----------|------|----------|-------------|
| `name` | 文字列 | はい | コンプライアンス要件の名前。 |
| `description` | 文字列 | はい | 要件によって強制される内容に関する詳細な説明。 |
| `controls` | 配列 | はい | 要件を実装するコントロールオブジェクトの配列。 |

#### コントロールの構造 {#control-structure}

`controls`配列内の各コントロールでは、特定のチェックを定義します:

| プロパティ | タイプ | 必須 | 説明 |
|----------|------|----------|-------------|
| `name` | 文字列 | はい | GitLabコントロールID（例: `scanner_sast_running`）。 |
| `control_type` | 文字列 | はい | GitLabコントロールでは常に`"internal"`。 |
| `expression` | オブジェクト | はい | コントロールの評価ロジックを定義します。 |

#### 式オブジェクト {#expression-object}

`expression`オブジェクトでは、コントロールがどのように評価されるかを定義します:

| プロパティ | タイプ | 必須 | 説明 |
|----------|------|----------|-------------|
| `field` | 文字列 | はい | 評価するフィールド名（コントロール名と一致します）。 |
| `operator` | 文字列 | はい | 比較演算子（`=`、`>=`、`<=`、`>`、`<`）。 |
| `value` | 混合 | はい | 期待される値（ブール値、数値、または文字列）。 |

#### JSONテンプレート構造の例 {#example-json-template-structure}

次に、全体の構造を示す簡略化された例を示します:

```json
{
  "name": "Example Compliance Framework",
  "description": "Example framework demonstrating JSON structure",
  "color": "#1f75cb",
  "requirements": [
    {
      "name": "Security Scanning Requirement",
      "description": "Ensure security scanning is enabled for all projects",
      "controls": [
        {
          "name": "scanner_sast_running",
          "control_type": "internal",
          "expression": {
            "field": "scanner_sast_running",
            "operator": "=",
            "value": true
          }
        },
        {
          "name": "minimum_approvals_required_2",
          "control_type": "internal",
          "expression": {
            "field": "minimum_approvals_required",
            "operator": ">=",
            "value": 2
          }
        }
      ]
    }
  ]
}
```

## 要件 {#requirements}

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 17.11で`enable_standards_adherence_dashboard_v2`[フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/186525)されました。デフォルトでは有効になっています。
- GitLab 18.3で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/535563)になりました。機能フラグ`enable_standards_adherence_dashboard_v2`は削除されました。

{{< /history >}}

GitLab Ultimateでは、コンプライアンスフレームワークに特定の**要件**を定義できます。要件は、1つ以上のコントロールで構成されます。コントロールとは、そのフレームワークが割り当てられたプロジェクトの設定や動作に対するチェックです。各要件には、最大5つのコントロールを含めることができます。

各コントロールには、スケジュールされたスキャンまたはトリガーされたスキャンの際に、GitLabがプロジェクトの準拠状況を評価するために使用するロジックが含まれています。準拠状況の追跡方法の詳細については、[コンプライアンスステータスレポート](../compliance_center/compliance_status_report.md)を参照してください。

フレームワーク要件には、GitLabコンプライアンスコントロールまたは外部コントロールを使用できます。

### GitLabコンプライアンスコントロール {#gitlab-compliance-controls}

{{< history >}}

- GitLab 18.7以降では、[セキュリティスキャナーコントロールで、パイプラインの成功を必要としなくなりました](https://gitlab.com/gitlab-org/gitlab/-/work_items/579849)。

{{< /history >}}

GitLabコンプライアンスコントロールは、GitLabコンプライアンスフレームワークで使用できます。コントロールとは、コンプライアンスフレームワークが割り当てられたプロジェクトの設定や動作に対するチェックです。

GitLabコンプライアンスコントロールを組み合わせて、[コンプライアンス標準](compliance_standards.md)への準拠に役立てることができます。

> [!note]
> 実行中のスキャナーをチェックするセキュリティスキャナーコントロールは、[子パイプライン](../../../ci/pipelines/downstream_pipelines.md#parent-child-pipelines)で設定されたスキャナーを検出するのに失敗します。これらのコントロールを合格させるには、親パイプラインにセキュリティスキャナーを設定する必要があります。詳細については、[イシュー595632](https://gitlab.com/gitlab-org/gitlab/-/work_items/595632)を参照してください。

<!-- Updates to control names must be reflected also in compliance_standards.md -->

| コントロール名                                             | コントロールID                                                 | 説明 |
|:---------------------------------------------------------|:-----------------------------------------------------------|:------------|
| APIセキュリティが実行中                                     | `scanner_api_security_running`                             | プロジェクトのデフォルトブランチのパイプラインで、[APIセキュリティスキャン](../../application_security/api_security/_index.md)が設定され、実行されていることを確認します。 |
| 1件以上の承認                                    | `minimum_approvals_required_1`                             | マージリクエストがマージされる前に[1件以上の承認を必要と](../../project/merge_requests/approvals/_index.md)することを保証します。 |
| 2件以上の承認                                   | `minimum_approvals_required_2`                             | マージリクエストをマージする前に、[少なくとも2件の承認が必要](../../project/merge_requests/approvals/_index.md)であることを確認します。 |
| 認証SSOが有効                                         | `auth_sso_enabled`                                         | プロジェクトで[シングルサインオン（SSO）認証が有効になっていることを保証します。](../../group/saml_sso/_index.md) |
| 作成者が承認したマージリクエストは禁止されています               | `merge_request_prevent_author_approval`                    | マージリクエストの作成者が[自分の変更を承認できない](../../project/merge_requests/approvals/_index.md)ことを確認します。 |
| ブランチの削除が無効                                 | `branch_deletion_disabled`                                 | [ブランチを削除できない](../../project/repository/branches/protected.md)ことを確認します。 |
| CI/CDジョブトークンのスコープが有効                            | `cicd_job_token_scope_enabled`                             | [CI/CDジョブトークン](../../../ci/jobs/ci_job_token.md)のスコープ制限が有効になっていることを確認します。 |
| コード変更にはコードオーナーが必要                         | `code_changes_requires_code_owners`                        | コード変更には[コードオーナー](../../project/codeowners/_index.md)の承認が必要であることを確認します。 |
| コードオーナーの承認が必要                             | `code_owner_approval_required`                             | [コードオーナーファイル](../../project/codeowners/_index.md)が設定されていることを保証します。 |
| コード品質実行中                                     | `scanner_code_quality_running`                             | プロジェクトのデフォルトブランチのパイプラインで、[Code Qualityスキャン](../../../ci/testing/code_quality.md)が設定され、実行されていることを確認します。 |
| コミッターによるマージリクエストの承認を禁止           | `merge_request_prevent_committers_approval`                | マージリクエストにコミットしたユーザーが、[そのマージリクエストを承認できない](../../project/merge_requests/approvals/_index.md)ことを確認します。 |
| コンテナスキャンが実行中                               | `scanner_container_scanning_running`                       | プロジェクトのデフォルトブランチのパイプラインで、[コンテナスキャン](../../application_security/container_scanning/_index.md)が設定され、実行されていることを確認します。 |
| DASTが実行中                                             | `scanner_dast_running`                                     | プロジェクトのデフォルトブランチのパイプラインで、[動的アプリケーションセキュリティテスト（DAST）](../../application_security/dast/_index.md)が設定され、実行されていることを確認します。 |
| デフォルトブランチが保護されている                                 | `default_branch_protected`                                 | デフォルトブランチで[保護ルール](../../project/repository/branches/protected.md)が有効になっていることを確認します。 |
| 直接プッシュからデフォルトブランチを保護                | `default_branch_protected_from_direct_push`                | [デフォルトブランチへの直接プッシュを禁止](../../project/repository/branches/protected.md)します。 |
| ユーザーがデフォルトブランチにマージ可能                           | `default_branch_users_can_merge`                           | [ユーザーがデフォルトブランチに変更をマージできるかどうか](../../project/repository/branches/protected.md)を制御します。 |
| ユーザーがデフォルトブランチにプッシュ可能                            | `default_branch_users_can_push`                            | [ユーザーがデフォルトブランチに直接プッシュできるかどうか](../../project/repository/branches/protected.md)を制御します。 |
| 依存関係スキャンが実行中                              | `scanner_dep_scanning_running`                             | プロジェクトのデフォルトブランチのパイプラインで、[依存関係スキャン](../../application_security/dependency_scanning/_index.md)が設定され、実行されていることを確認します。**注**: GitLab Self-Managedインスタンス（18.4以降）では、[SBOMベースの依存関係スキャン](../../application_security/dependency_scanning/dependency_scanning_sbom/_index.md)を使用する場合、アーティファクトの違いにより、このコントロールが失敗する可能性があります。[互換性に関する考慮事項](../../application_security/dependency_scanning/dependency_scanning_sbom/troubleshooting_ds_sbom_analyzer.md#compliance-framework-compatibility)を参照してください。 |
| リポジトリごとに2人の管理者を確保                 | `ensure_2_admins_per_repo`                                 | 各プロジェクトに[少なくとも2人のオーナー](../../project/members/_index.md)が割り当てられていることを確認します。 |
| エラートラッキングが有効                                   | `error_tracking_enabled`                                   | プロジェクトで[エラートラッキング](../../../operations/error_tracking.md)が有効になっていることを確認します。 |
| 強制プッシュが無効                                      | `force_push_disabled`                                      | リポジトリへの[強制プッシュ](../../project/repository/branches/protected.md)を防止します。 |
| プロジェクトのフォークが存在する                              | `has_forks`                                                | プロジェクトが[フォークされている](../../project/repository/forking_workflow.md)ことを確認します |
| GitLabライセンスレベルがUltimate                            | `gitlab_license_level_ultimate`                            | GitLabインスタンスで[Ultimateライセンス](https://about.gitlab.com/pricing/feature-comparison/)が使用されていることを確認します。 |
| 有効なCI/CD設定がある                            | `has_valid_ci_config`                                      | プロジェクトに[有効なCI/CD設定](../../../ci/yaml/_index.md)があることを確認します。 |
| IaCスキャンが実行中                                     | `scanner_iac_running`                                      | プロジェクトのデフォルトブランチのパイプラインで[Infrastructure as Code（IaC）スキャン](../../application_security/iac_scanning/_index.md)が設定され、実行されていることを確認します。 |
| 内部表示レベルを禁止                         | `project_visibility_not_internal`                          | プロジェクトが[内部表示レベル](../../public_access.md)に設定されていないことを確認します。 |
| イシュートラッキングが有効                                   | `issue_tracking_enabled`                                   | プロジェクトで[イシュートラッキング](../../project/issues/_index.md)が有効になっていることを確認します。 |
| ライセンスコンプライアンスが実行中                               | `scanner_license_compliance_running`                       | プロジェクトのデフォルトブランチのパイプラインで、[ライセンスコンプライアンススキャン](../license_approval_policies.md)が設定され、実行されていることを確認します。 |
| マージリクエストのコミットで承認をリセット                    | `merge_request_commit_reset_approvals`                     | [マージリクエストに新しいコミットが追加されたときに承認がリセット](../../project/merge_requests/approvals/settings.md)されることを確認します。 |
| マージリクエストの承認ルールの編集を禁止            | `merge_requests_approval_rules_prevent_editing`            | [マージリクエストの承認ルール](../../project/merge_requests/approvals/settings.md)を編集できないことを確認します。 |
| マージリクエストにはコードオーナーの承認が必要               | `merge_requests_require_code_owner_approval`               | マージリクエストに[コードオーナー](../../project/codeowners/_index.md)の承認が必要であることを確認します。 |
| 管理者よりもメンバーが多い                                 | `more_members_than_admins`                                 | プロジェクトに割り当てられた管理者[（オーナーまたはメンテナー）](../../project/members/_index.md)の数が、メンバー総数より少ないことを確認します。 |
| パッケージハンターはトリアージされていない結果がありません                     | `package_hunter_no_findings_untriaged`                     | [Package Hunter](../../application_security/triage/_index.md)のすべての検出結果がトリアージ済みであることを確認します。 |
| プロジェクトがアーカイブされていない                                     | `project_archived`                                         | プロジェクトが[アーカイブされている](../../project/settings/_index.md)かどうかをチェックします。通常、`false`であれば準拠しています。 |
| プロジェクトが削除対象としてマークされていない                          | `project_marked_for_deletion`                              | プロジェクトが[削除対象としてマークされている](../../project/settings/_index.md)かどうかをチェックします。`false`は準拠しています。 |
| プロジェクトのパイプラインは公開されていません                             | `project_pipelines_not_public`                             | [プロジェクトのパイプラインが一般公開されていない](../../../ci/pipelines/settings.md)ことを確認します。[プロジェクトの表示レベル](../../public_access.md)は考慮されません。 |
| プロジェクトリポジトリが存在する                                | `project_repo_exists`                                      | プロジェクトに[Gitリポジトリ](../../../topics/git/_index.md)が存在することを確認します。 |
| プロジェクトの表示レベルが一般公開ではない                            | `project_visibility_not_public`                            | プロジェクトの[表示レベルが一般公開](../../public_access.md)に設定されていないことを確認します。 |
| 保護ブランチが存在する                                 | `protected_branches_set`                                   | プロジェクトに[保護ブランチ](../../project/repository/branches/protected.md)が含まれていることを確認します。 |
| プッシュ保護が有効                                  | `push_protection_enabled`                                  | プロジェクトで[シークレットプッシュ保護](../../application_security/secret_detection/secret_push_protection/_index.md)が有効になっていることを確認します。 |
| ブランチが最新であることを必須にする                                | `require_branch_up_to_date`                                | マージする前に、[ソースブランチがターゲットブランチに対して最新である](../../project/merge_requests/methods/_index.md)ことを確認します。 |
| 線形履歴を必須にする                                   | `require_linear_history`                                   | マージコミットを禁止することで、[線形のコミット履歴](../../project/merge_requests/methods/_index.md#fast-forward-merge)を維持します。 |
| 組織レベルでMFAを必須にする                        | `require_mfa_at_org_level`                                 | 組織レベルで[多要素認証](../../profile/account/two_factor_authentication.md)が必須になっていることを確認します。 |
| コントリビューターに対してMFAを必須にする                             | `require_mfa_for_contributors`                             | [コントリビューターが多要素認証を有効にしている](../../profile/account/two_factor_authentication.md)ことを確認します。 |
| 署名済みコミットを必須にする                                  | `require_signed_commits`                                   | [署名済みコミット](../../project/repository/signed_commits)が必須になっていることを確認します。 |
| プッシュ時の承認リセット                                  | `reset_approvals_on_push`                                  | マージリクエストに[新しいコミットがプッシュされたときに、承認がリセットされる](../../project/merge_requests/approvals/settings.md)ことを確認します。 |
| ディスカッションの解決を必須にする                             | `resolve_discussions_required`                             | マージを許可する前に、すべての[ディスカッションを解決する必要がある](../../discussions/_index.md)ことを確認します。 |
| プッシュ/マージのアクセスを制限                               | `restrict_push_merge_access`                               | [保護ブランチ](../../project/repository/branches/protected.md)へのプッシュまたはマージを実行できるユーザーを制限します。 |
| 制限されたビルドアクセス制御                                  | `restricted_build_access`                                  | [ビルドアーティファクトとパイプライン出力へのアクセス制御が制限されている](../../../ci/pipelines/settings.md)ことを確認します。 |
| 古いリポジトリを確認してアーカイブ                    | `review_and_archive_stale_repos`                           | 古いリポジトリが確認され、[アーカイブされている](../../project/settings/_index.md)ことを確認します。 |
| 非アクティブなユーザーを確認して削除                         | `review_and_remove_inactive_users`                         | [非アクティブなユーザー](../../../administration/admin_area.md)が確認され、削除されていることを確認します。 |
| SASTが実行中                                             | `scanner_sast_running`                                     | プロジェクトのデフォルトブランチのパイプラインで、[静的アプリケーションセキュリティテスト](../../application_security/sast/_index.md)（SAST）が設定され、実行されていることを確認します。 |
| シークレット検出が実行中                                 | `scanner_secret_detection_running`                         | プロジェクトのデフォルトブランチのパイプラインで[シークレット検出スキャン](../../application_security/secret_detection/_index.md)が設定され、実行されていることを確認します。 |
| 安全なWebhook                                          | `secure_webhooks`                                          | [Webhook](../../project/integrations/webhooks.md)が安全に設定されていることを確認します。 |
| 古いブランチのクリーンアップが有効                             | `stale_branch_cleanup_enabled`                             | [古いブランチの自動クリーンアップ](../../project/repository/branches/_index.md)が有効になっていることを確認します。 |
| ステータスチェックを必須にする                                   | `status_checks_required`                                   | マージを許可する前に、[ステータスチェック](../../project/merge_requests/status_checks.md)に合格する必要があることを確認します。 |
| ステータスページが設定済み                                   | `status_page_configured`                                   | プロジェクトに[ステータスページ](../../../operations/incident_management/status_page.md)が設定されていることを確認します。 |
| リポジトリに厳格な権限を設定                         | `strict_permissions_for_repo`                              | リポジトリへのアクセスに[厳格な権限](../../permissions.md)が設定されていることを確認します。 |
| Terraformが有効                                        | `terraform_enabled`                                        | プロジェクトで[Terraformインテグレーション](../../../administration/terraform_state.md)が有効になっていることを確認します。 |
| ユーザー定義のCI/CD変数をメンテナーに制限   | `project_user_defined_variables_restricted_to_maintainers` | [パイプラインをトリガーするときにユーザー定義変数を渡せる](../../../ci/variables/_index.md)のが、メンテナーロール以上のユーザーに限られていることを確認します。 |
| 脆弱性のSLO日数がしきい値を超過                  | `vulnerabilities_slo_days_over_threshold`                  | SLOしきい値（180日）内で[脆弱性が対処される](../../application_security/vulnerabilities/_index.md)ことを保証します。 |

### 外部コントロール {#external-controls}

{{< history >}}

- GitLab 18.1で外部コントロール名が[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/192177)されました。

{{< /history >}}

外部コントロールは、外部コントロールまたは要件のステータスをリクエストする、外部システムへのAPIコールです。

サードパーティツールにデータを送信する外部コントロールを作成できます。

[コンプライアンススキャン](../compliance_center/compliance_status_report.md#scan-timing-and-triggers)が実行されると、GitLabは通知を送信します。ユーザーまたは自動化されたワークフローは、GitLabの外部からコントロールのステータスを更新できます。

このインテグレーションにより、ServiceNowなどのサードパーティ製ワークフローツールや、任意のカスタムツールと連携できます。サードパーティツールが関連するステータスを返します。そのステータスが[コンプライアンスステータスレポート](../compliance_center/compliance_status_report.md)に表示されます。

外部コントロールは、個々のプロジェクトごとに設定できます。外部コントロールはプロジェクト間で共有されません。外部コントロールのステータスが6時間を超えて保留中のままである場合、ステータスチェックは失敗します。

#### 外部コントロールを追加する {#add-external-controls}

フレームワークを作成または編集する際に外部コントロールを追加するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**フレームワーク**タブを選択します。
1. **新規フレームワーク**を選択するか、既存のフレームワークを編集します。
1. **要件**セクションで、**新しい要件**を選択します。
1. **外部コントロールの追加**を選択します。
1. フィールドで、**外部コントロール名**、**外部URL**、および **`HMAC`共有シークレット** を編集します。
1. オプション。コンプライアンススキャン中にGitLabが外部サービスに通知を送信するかどうかを制御するには、**Pingを有効化**切替をオフにします。
1. **フレームワークへの変更を保存**を選択して、要件を保存します。

#### Pingを有効化設定 {#ping-enabled-setting}

{{< history >}}

- GitLab 18.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/538898)されました。

{{< /history >}}

**Pingを有効化**設定は、GitLabが12時間ごとに外部システムに対して外部コントロールのステータス更新をリクエストするかどうかを制御します。

- 有効（デフォルト）: GitLabは12時間ごとに外部サービスのURLにHTTPリクエストを自動的に送信し、レスポンスに基づいて外部コントロールのステータスを更新します。
- 無効: GitLabは外部サービスに通知を送信せず、コンプライアンスフレームワークのUIでは外部コントロールに**無効**バッジが表示されます。外部コントロールのステータスをリクエストするには、[外部コントロールAPI](../../../api/external_controls.md)を手動で使用する必要があります。

#### 外部コントロールのライフサイクル {#external-control-lifecycle}

 外部コントロールには**非同期**のワークフローがあります。[コンプライアンススキャン](../compliance_center/compliance_status_report.md#scan-timing-and-triggers)が実行されると、外部サービスにペイロードを送信します。

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
sequenceDiagram
    accTitle: Workflow for external compliance controls
    accDescr: GitLab sends a requirement payload to an external service and receives a control response for compliance validation.

    GitLab->>+External service: Requirement payload
    External service-->>-GitLab: Control response
    Note over External service,GitLab: Response includes SHA at HEAD
```

ペイロードが受信されると、外部サービスは必要なプロセスを実行できます。外部サービスは、REST APIを使用して、応答をマージリクエストにポストできます。

外部コントロールには、3つのステータスのいずれかがあります。

| ステータス    | 説明 |
|:----------|:------------|
| `pending` | デフォルトのステータス。外部サービスからのレスポンスを受信していません。 |
| `pass`  | 外部サービスから応答が受信され、外部コントロールは外部サービスによって承認されました。 |
| `fail`  | 外部サービスからレスポンスを受信し、外部サービスによって外部コントロールが拒否されました。 |

GitLabの外部で何らかの変更があった場合、[APIを使用して外部コントロールのステータス](../../../api/external_controls.md)を設定できます。最初にペイロードが送信されるのを待つ必要はありません。

#### 外部コントロールのペイロードの例 {#external-control-payload-example}

コンプライアンススキャン中にGitLabが外部サービスに通知を送信すると、ペイロードにはプロジェクトの詳細情報が含まれます。次に、JSONペイロード構造の例を示します:

```json
{
  "id": 123456,
  "description": "Project for compliance testing and validation",
  "name": "Compliance Test Project",
  "name_with_namespace": "acme-corp / engineering / security / compliance-test-project",
  "path": "compliance-test-project",
  "path_with_namespace": "acme-corp/engineering/security/compliance-test-project",
  "created_at": "2024-01-15T10:30:00.000Z",
  "tag_list": ["compliance", "security"],
  "topics": ["governance", "audit"],
  "ssh_url_to_repo": "git@gitlab.com:acme-corp/engineering/security/compliance-test-project.git",
  "http_url_to_repo": "https://gitlab.com/acme-corp/engineering/security/compliance-test-project.git",
  "web_url": "https://gitlab.com/acme-corp/engineering/security/compliance-test-project",
  "avatar_url": "https://gitlab.com/uploads/-/system/project/avatar/123456/avatar.png",
  "star_count": 5,
  "last_activity_at": "2024-11-20T14:25:30.000Z",
  "visibility": "private",
  "namespace": {
    "id": 654321,
    "name": "Security Group",
    "path": "security",
    "kind": "group",
    "full_path": "acme-corp/engineering/security",
    "parent_id": 654320,
    "avatar_url": "https://gitlab.com/uploads/-/system/group/avatar/654321/avatar.png",
    "web_url": "https://gitlab.com/groups/acme-corp/engineering/security"
  },
  "container_registry_image_prefix": "registry.gitlab.com/acme-corp/engineering/security/compliance-test-project",
  "_links": {
    "self": "https://gitlab.com/api/v4/projects/123456",
    "issues": "https://gitlab.com/api/v4/projects/123456/issues",
    "merge_requests": "https://gitlab.com/api/v4/projects/123456/merge_requests",
    "repo_branches": "https://gitlab.com/api/v4/projects/123456/repository/branches",
    "labels": "https://gitlab.com/api/v4/projects/123456/labels",
    "events": "https://gitlab.com/api/v4/projects/123456/events",
    "members": "https://gitlab.com/api/v4/projects/123456/members",
    "cluster_agents": "https://gitlab.com/api/v4/projects/123456/cluster_agents"
  },
  "marked_for_deletion_at": null,
  "marked_for_deletion_on": null,
  "packages_enabled": true,
  "empty_repo": false,
  "archived": false,
  "resolve_outdated_diff_discussions": false,
  "container_expiration_policy": {
    "cadence": "1d",
    "enabled": false,
    "keep_n": 10,
    "older_than": "90d",
    "name_regex": ".*",
    "name_regex_keep": null,
    "next_run_at": "2024-01-16T10:30:00.000Z"
  },
  "repository_object_format": "sha1",
  "issues_enabled": true,
  "merge_requests_enabled": true,
  "wiki_enabled": true,
  "jobs_enabled": true,
  "snippets_enabled": true,
  "container_registry_enabled": true,
  "service_desk_enabled": true,
  "can_create_merge_request_in": false,
  "issues_access_level": "enabled",
  "repository_access_level": "enabled",
  "merge_requests_access_level": "enabled",
  "forking_access_level": "enabled",
  "wiki_access_level": "enabled",
  "builds_access_level": "enabled",
  "snippets_access_level": "enabled",
  "pages_access_level": "private",
  "analytics_access_level": "enabled",
  "container_registry_access_level": "enabled",
  "security_and_compliance_access_level": "private",
  "releases_access_level": "enabled",
  "environments_access_level": "enabled",
  "feature_flags_access_level": "enabled",
  "infrastructure_access_level": "enabled",
  "monitor_access_level": "enabled",
  "model_experiments_access_level": "enabled",
  "model_registry_access_level": "enabled",
  "package_registry_access_level": "enabled",
  "emails_disabled": false,
  "emails_enabled": true,
  "show_diff_preview_in_email": true,
  "shared_runners_enabled": true,
  "lfs_enabled": true,
  "creator_id": 111222,
  "import_status": "none",
  "open_issues_count": 3,
  "description_html": "<p>Project for compliance testing and validation</p>",
  "updated_at": "2024-11-20T14:25:30.000Z",
  "public_jobs": true,
  "shared_with_groups": [],
  "only_allow_merge_if_pipeline_succeeds": false,
  "allow_merge_on_skipped_pipeline": null,
  "request_access_enabled": true,
  "only_allow_merge_if_all_discussions_are_resolved": false,
  "remove_source_branch_after_merge": true,
  "printing_merge_request_link_enabled": true,
  "merge_method": "merge",
  "merge_request_title_regex": null,
  "merge_request_title_regex_description": null,
  "squash_option": "default_off",
  "enforce_auth_checks_on_uploads": true,
  "suggestion_commit_message": null,
  "merge_commit_template": null,
  "squash_commit_template": null,
  "issue_branch_template": null,
  "warn_about_potentially_unwanted_characters": true,
  "autoclose_referenced_issues": true,
  "max_artifacts_size": null,
  "approvals_before_merge": 0,
  "mirror": false,
  "external_authorization_classification_label": "",
  "requirements_enabled": true,
  "requirements_access_level": "enabled",
  "security_and_compliance_enabled": false,
  "compliance_frameworks": ["SOC 2 Compliance Framework"],
  "merge_pipelines_enabled": false,
  "merge_trains_enabled": false,
  "merge_trains_skip_train_allowed": false,
  "only_allow_merge_if_all_status_checks_passed": false,
  "allow_pipeline_trigger_approve_deployment": false,
  "prevent_merge_without_jira_issue": false,
  "auto_duo_code_review_enabled": false,
  "duo_remote_flows_enabled": true,
  "duo_foundational_flows_enabled": true,
  "spp_repository_pipeline_access": false,
  "project_control_compliance_status": {
    "status": "pending",
    "compliance_requirements_control_id": 100001,
    "project_id": 123456,
    "compliance_requirement_id": 200001,
    "namespace_id": 654321,
    "id": 300001,
    "created_at": "2024-11-26T10:00:00.000Z",
    "updated_at": "2024-11-26T10:00:00.000Z",
    "requirement_status_id": null
  }
}
```

外部サービスはこの情報を使用してコンプライアンスチェックを実行し、[外部コントロールAPI](../../../api/external_controls.md)を使用して、適切なコントロールステータスを返すことができます。

### 要件を追加する {#add-requirements}

フレームワークを作成または編集する際に要件を追加するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**フレームワーク**タブを選択します。
1. **新規フレームワーク**を選択するか、既存のフレームワークを編集します。
1. **要件**セクションで、**新しい要件**を選択します。
1. ダイアログで**名前**と**説明**を追加します。
1. **GitLabコントロールを追加する**を選択して、コントロールを追加します。
1. コントロールのドロップダウンリストで、コントロールを検索して選択します。
1. **フレームワークへの変更を保存**を選択して、要件を保存します。

### 要件を編集する {#edit-requirements}

フレームワークを作成または編集する際に要件を編集するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **コンプライアンスセンター**を選択します。
1. ページで、**フレームワーク**タブを選択します。
1. **新規フレームワーク**を選択するか、既存のフレームワークを編集します。
1. **要件**セクションで、**アクション** > **編集**を選択します。
1. ダイアログで**名前**と**説明**を編集します。
1. **GitLabコントロールを追加する**を選択して、コントロールを追加します。
1. コントロールのドロップダウンリストで、コントロールを検索して選択します。
1. コントロールを削除するには、{{< icon name="remove" >}}を選択します。
1. **フレームワークへの変更を保存**を選択して、要件を保存します。

## トラブルシューティング {#troubleshooting}

コンプライアンスフレームワークを使用する場合、次のような問題が発生する可能性があります。

### エラー: `Unable to determine the correct upload URL` {#error-unable-to-determine-the-correct-upload-url}

[コンプライアンスフレームワークをインポート](#import-a-compliance-framework-from-a-json-file)する際に、JSONテンプレートと同じ名前のコンプライアンスフレームワークがすでに存在する場合、このエラーが発生します。
