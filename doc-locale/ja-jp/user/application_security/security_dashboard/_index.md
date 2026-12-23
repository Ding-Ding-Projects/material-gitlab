---
stage: Security Risk Management
group: Security Insights
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: セキュリティダッシュボード
description: セキュリティダッシュボード、脆弱性の傾向、プロジェクト評価、およびメトリクス。
---

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.6で高度な検索機能を備えた新しいダッシュボードが`project_security_dashboard_new`および`group_security_dashboard_new`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/570504)されました。これらのフラグはデフォルトで無効になっています。
- 高度な検索機能を備えた新しいダッシュボードが、GitLab 18.7の[GitLab.com、GitLab Self-Managed、GitLab Dedicatedで有効](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/215574)になりました。
- 高度な検索機能を備えた新しいダッシュボードが、GitLab 18.8で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/107661)になりました。機能フラグ`project_security_dashboard_new`および`group_security_dashboard_new`は削除されました。

{{< /history >}}

GitLab 18.6で、[高度な脆弱性管理](../vulnerability_report/_index.md#advanced-vulnerability-management)を使用する改良版のセキュリティダッシュボードが導入されました。

新しいダッシュボードは、GitLab.comとGitLab Dedicatedではデフォルトで有効になっています。GitLab Self-Managedのユーザーが新しいダッシュボードにアクセスするには、高度な脆弱性管理を有効にする必要があります。

組織で高度な脆弱性管理が有効になっていない場合は、[レガシーセキュリティダッシュボード](#legacy-security-dashboards)を参照してください。

## セキュリティダッシュボード {#security-dashboards}

{{< history >}}

- GitLab 18.6で[高度な脆弱性管理](../vulnerability_report/_index.md#advanced-vulnerability-management)を使用する新しいダッシュボードが`project_security_dashboard_new`および`group_security_dashboard_new`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/570504)されました。これらのフラグはデフォルトで無効になっています。
- 新しいダッシュボードは、GitLab 18.7の[GitLab Self-ManagedおよびGitLab Dedicatedで有効](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/215574)になりました。
- 新しいダッシュボードは、GitLab 18.8で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/107661)になりました。機能フラグ`project_security_dashboard_new`および`group_security_dashboard_new`は削除されました。

{{< /history >}}

セキュリティダッシュボードを使用して、アプリケーションのセキュリティ対策状況を評価します。GitLabには、プロジェクトで実行される[セキュリティスキャナー](../detect/_index.md)によって検出された脆弱性に関するメトリクス、評価、およびチャートのコレクションが用意されています。セキュリティダッシュボードには、次のデータが表示されます:

- グループ内のすべてのプロジェクトにおける30日、60日、または90日の期間にわたる脆弱性の傾向。
- 重大度別のオープンな脆弱性の総数。
- プロジェクト全体の脆弱性リスクを比較するための合計リスクスコア。

### 前提条件 {#prerequisites}

プロジェクト、グループ、または組織のセキュリティダッシュボードを表示するには、次の要件を満たしている必要があります:

- グループまたはプロジェクトのセキュリティマネージャー、デベロッパー、メンテナー、またはオーナーロールを持っていること。
- 組織のオーナーロールを持っていること。
- プロジェクトに少なくとも1つの[セキュリティスキャナー](../detect/_index.md)が設定されていること。
- プロジェクトの[デフォルトブランチ](../../project/repository/branches/default.md)でセキュリティスキャンが正常に実行されていること。
- プロジェクトで少なくとも1つの脆弱性が検出されていること。
- [高度な脆弱性管理](../vulnerability_report/_index.md#advanced-vulnerability-management)（[高度な検索](../../search/advanced_search.md)が有効）。

> [!note]
> セキュリティダッシュボードには、[デフォルトブランチ](../../project/repository/branches/default.md)で最後に完了したパイプラインのスキャン結果が表示されます。ダッシュボードは、デフォルトブランチで実行された完了済みのパイプラインの結果で更新されます。マージされていない他のブランチからのパイプラインで検出された脆弱性は含まれません。

### セキュリティダッシュボードを表示する {#viewing-the-security-dashboard}

{{< history >}}

- GitLab 19.3で組織セキュリティダッシュボードが`organization_security_dashboard`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/245508)されました。デフォルトでは無効になっています。

{{< /history >}}

セキュリティダッシュボードには、デフォルトブランチで検出された脆弱性のデータを基に作成された、フィルター可能なチャートとパネルが表示されます。チャートとパネルには、オープンな（トリアージが必要、または確認済みステータスの）脆弱性のみが含まれ、検出されなくなった脆弱性は除外されます。

プロジェクト、グループ、または組織のセキュリティダッシュボードを表示できます。各ダッシュボードでは、セキュリティ対策状況をそれぞれ異なる視点から確認できます。

3つのダッシュボードすべてに、次のものが含まれます:

- [チャート](#charts)
  - [時間経過による脆弱性の推移](#vulnerabilities-over-time)
  - [脆弱性の重大度パネル](#vulnerability-severity-panel)
  - [Risk score](#risk-score-panel)
  - [経過時間ごとの脆弱性](#vulnerabilities-by-age)
  - [CWEトップ10](#top-10-cwes)
- [ダッシュボード全体のフィルタリング](#filter-the-entire-dashboard)

[SASTトリアージと修復ファネル](#sast-triage-and-remediation-funnel)チャートと[PDFとしてエクスポート](#export-as-pdf)オプションは、プロジェクトおよびグループのダッシュボードでのみ利用できます。

プロジェクトまたはグループのセキュリティダッシュボードを表示するには:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトまたはグループを見つけます。
1. 左側のサイドバーで、**安全** > **セキュリティダッシュボード**を選択します。

組織のセキュリティダッシュボードを表示するには:

1. トップバーで、**検索または移動先**を選択し、組織を検索します。
1. 左側のサイドバーで、**安全** > **セキュリティダッシュボード**を選択します。

### プロジェクトセキュリティダッシュボード {#project-security-dashboard}

プロジェクトセキュリティダッシュボードには、プロジェクトのデフォルトブランチで検出された脆弱性が表示されます。これには以下が含まれます:

- [**時間経過による脆弱性の推移**](#vulnerabilities-over-time)チャート。最大90日間の履歴が含まれます。
- [**重大度のパネル**](#vulnerability-severity-panel)。重大度別にオープンな脆弱性が表示されます。
- [**リスクスコア**](#risk-score-panel)パネル。プロジェクト全体のセキュリティリスクが表示されます。
- [**経過時間ごとの脆弱性**](#vulnerabilities-by-age)チャート。未解決の脆弱性が経過期間別にグループ化されます。
- [**CWEトップ10**](#top-10-cwes)チャート。最も一般的な10件のCWEが表示されます。
- [**SASTトリアージと修復ファネル**](#sast-triage-and-remediation-funnel)チャート。GitLab Duoが処理するステージを含め、重大度が重大および高のSAST脆弱性について、検出から修正までどのように進行するかが表示されます。

未解決の脆弱性とは、トリアージが必要または確認済みステータスの脆弱性です。ステータスが却下済みまたは解決済みのクローズされた脆弱性は、これらのチャートには含まれません。

![プロジェクトセキュリティダッシュボード](img/project_security_dashboard_v18_5.png)

### グループセキュリティダッシュボード {#group-security-dashboard}

グループセキュリティダッシュボードは、グループとそのサブグループ内のすべてのプロジェクトのデフォルトブランチで見つかった脆弱性の概要を示します。グループセキュリティダッシュボードには、以下が表示されます:

- [**時間経過による脆弱性の推移**](#vulnerabilities-over-time)チャート。最大90日間の履歴が含まれます。
- [**重大度のパネル**](#vulnerability-severity-panel)。重大度別にオープンな脆弱性が表示されます。
- [**リスクスコア**](#risk-score-panel)パネル。リスクの合計と各プロジェクトのリスクが表示されるパネル。
- [**経過時間ごとの脆弱性**](#vulnerabilities-by-age)チャート。未解決の脆弱性が経過期間別にグループ化されるチャート。
- [**CWEトップ10**](#top-10-cwes)チャート。最も一般的な10件のCWEが表示されます。
- [**SASTトリアージと修復ファネル**](#sast-triage-and-remediation-funnel)チャート。GitLab Duoが処理するステージを含め、重大度が重大および高のSAST脆弱性について、検出から修正までどのように進行するかが表示されます。

### 組織セキュリティダッシュボード {#organization-security-dashboard}

{{< history >}}

- GitLab 19.3で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/245508)され、[機能フラグ](../../../administration/feature_flags/_index.md) `organization_security_dashboard`とともに提供されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。この機能はテストには利用できますが、本番環境での使用には適していません。

組織セキュリティダッシュボードには、組織内のすべてのプロジェクトのデフォルトブランチで検出された脆弱性の概要が表示されます。ダッシュボードには以下が含まれます:

- [時間経過による脆弱性の推移](#vulnerabilities-over-time): 最大90日間の履歴を持つチャートです。
- [重大度パネル](#vulnerability-severity-panel): 重大度別にオープンな脆弱性を示すパネルです。
- [リスクスコア](#risk-score-panel): 総リスクと各プロジェクトのリスクを示すパネルです。
- [経過時間ごとの脆弱性](#vulnerabilities-by-age): 経過時間別にオープンな脆弱性をグループ化したチャートです。
- [CWEトップ10](#top-10-cwes): 最も一般的な10個のCWEを表示するチャートです。

> [!note]
> [SASTトリアージおよび修正ファネル](#sast-triage-and-remediation-funnel)チャートと[PDFとしてエクスポート](#export-as-pdf)オプションは、組織セキュリティダッシュボードでは利用できません。

### チャート {#charts}

セキュリティダッシュボードには、プロジェクトとグループの脆弱性を把握して対処するのに役立つ複数のチャートが含まれています。

#### 時間経過による脆弱性の推移 {#vulnerabilities-over-time}

**時間経過による脆弱性の推移**チャートは、プロジェクト、グループ、組織のダッシュボードで利用できます。これは、30日間、60日間、または90日間のオープンな脆弱性の推移を示します。デフォルトの範囲は30日間です。GitLabは脆弱性データを365日間保持します。

このチャートを使用すると、脆弱性がいつ導入されたか、および時間の経過とともにどのように変化したかを確認できます。

詳細を表示するには:

1. データポイントにカーソルを合わせると、その日の脆弱性の数が表示されます。
1. **期間セレクター**を使用して、表示期間を30日、60日、または90日に切り替えます。
1. 範囲ハンドル（{{< icon name="scroll-handle" >}}）をドラッグして、特定の期間を拡大表示します。
1. ドロップダウンを使用して、**重大度**（例: **重大**、**高**、**中**）でフィルタリングします。
1. ボタンを使用して、次のいずれかのオプションでデータをグループ化します:
   - **重大度**: 致命的、高、中、低、情報、不明。
   - **レポートの種類**: SAST、DAST、依存関係スキャンなど。
1. 90日を超えるデータを調べるには（ただし、過去365日以内）、[`SecurityMetrics.vulnerabilitiesOverTime` GraphQL API](../../../api/graphql/reference/_index.md#securitymetricsvulnerabilitiesovertime)を使用します。

![時間経過による脆弱性の推移](img/vulnerabilities_over_time_chart_v18_5.png)

#### 脆弱性の重大度パネル {#vulnerability-severity-panel}

脆弱性の重大度パネルには、[重大度](../vulnerabilities/severities.md)別の未解決の脆弱性の合計数が表示されます。

詳細を表示するには:

1. 重大度パネルで、調査する重大度を見つけます。
1. **表示**を選択します。
   - 脆弱性レポートが開き、その重大度の脆弱性のみが表示されます。
   - 設定済みのページレベルのフィルターもすべて適用されます。

![重大度レベル](img/security_dashboard_severity_panels_v18_5.png)

#### リスクスコアパネル {#risk-score-panel}

{{< history >}}

- グループダッシュボードのRisk scoreパネル:
  - GitLab 18.6で`security_dashboard_risk_score`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/570504)されました。デフォルトでは無効になっています。
  - GitLab 18.7の[GitLab.com、GitLab Self-Managed、GitLab Dedicatedで有効](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/215574)になりました。
  - GitLab 18.8で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/107661)になりました。機能フラグ`security_dashboard_risk_score`は削除されました。
- プロジェクトダッシュボードのリスクスコアチャート:
  - GitLab 18.11で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/work_items/591112)になりました。

{{< /history >}}

リスクスコアパネルには、グループまたはプロジェクト全体のセキュリティリスクが表示されます。パネルには2つのビューがあります:

1. **グループ化なし**（デフォルト）ビューには、グループのリスクスコアの合計が表示されます:
   - 円形ゲージの中央に、計算されたリスクスコアが表示されます。
   - カラーバーはリスクレベルを示します:
     - 緑: 低リスク
     - 黄: 中リスク
     - オレンジ: 高リスク
     - 赤: 重大リスク
1. 各プロジェクトのリスクスコアを比較するには、**プロジェクト**を選択します:
   - 各プロジェクトのタイルは、プロジェクトのリスクレベルに応じて色分けされます。
   - タイルにカーソルを合わせると、プロジェクト名とリスクスコアを含む詳細が表示されます。
   - タイルを選択してからプロジェクト名を選択すると、そのプロジェクトの脆弱性レポートが開きます。

![セキュリティダッシュボードのデフォルトビュー](img/group_security_dashboard_risk_score_v18_6.png)

![セキュリティダッシュボードのプロジェクトグリッドビュー](img/group_security_dashboard_total_risk_score_project_v18_6.png)

リスクスコアは、次のような複数の要因に基づいて計算されます:

- 脆弱性の重大度
- 脆弱性の経過期間
- KEV（既知の悪用された脆弱性）ステータス
- EPSS（Exploit Prediction Scoring System）スコア

#### 経過時間ごとの脆弱性 {#vulnerabilities-by-age}

{{< history >}}

- プロジェクトダッシュボードの経過時間ごとの脆弱性チャート:
  - GitLab 18.11で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/work_items/590979)になりました。

{{< /history >}}

**経過時間ごとの脆弱性**チャートは、プロジェクト、グループ、組織のダッシュボードで利用できます。このチャートには、未解決の脆弱性が最初に検出されてからの経過時間に基づく分布が表示されます。重大度またはレポートタイプ別に脆弱性をグループ化できるため、修正アクティビティが必要となる可能性がある箇所を特定できます。

詳細を表示するには:

1. データにカーソルを合わせると、その期間の脆弱性の数が表示されます。
1. ドロップダウンリストを使用して、**重大度**（例: **重大**、**高**、**中**）でフィルタリングします。
1. ボタンを使用して、次のいずれかのオプションでデータをグループ化します:
   - **重大度**: 致命的、高、中、低、情報、不明。
   - **レポートの種類**: SAST、DAST、依存関係スキャンなど。

![経過時間ごとの脆弱性](img/vulnerabilities_by_age_chart_v18_9.png)

#### CWEトップ10 {#top-10-cwes}

{{< history >}}

- GitLab 18.11で`new_security_dashboard_vulnerabilities_by_identifier`[フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/groups/gitlab-org/-/work_items/17422)されました。デフォルトでは有効になっています。
- GitLab 19.0で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/592130)になりました。機能フラグ`new_security_dashboard_vulnerabilities_by_identifier`は削除されました。

{{< /history >}}

**CWEトップ10**チャートは、プロジェクト、グループ、組織のダッシュボードで利用できます。このチャートには、プロジェクト、グループ、または組織の未解決の脆弱性に関連付けられている最も一般的な10件のCWE識別子が表示されます。

詳細を表示するには:

1. データポイントにカーソルを合わせると、CWEタイプごとの脆弱性の合計数が表示されます。
1. ドロップダウンリストを使用して、**重大度**（例: **重大**、**中**、**高**）でフィルタリングします。

![CWEトップ10](img/group_security_dashboard_top_10_cwes_v18_11.png)

#### SASTトリアージと修復ファネル {#sast-triage-and-remediation-funnel}

{{< history >}}

- GitLab 19.3で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/239423)され、[機能フラグ](../../../administration/feature_flags/_index.md) `security_dashboard_agentic_adoption`とともに提供されました。デフォルトでは有効になっています。
- GitLab 19.4で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253438)になりました。機能フラグ`security_dashboard_agentic_adoption`は削除されました。

{{< /history >}}

**SASTトリアージと修復ファネル**チャートは、グループおよびプロジェクトダッシュボードで利用できます。このチャートには、重大度が重大および高のSAST脆弱性について、30日、60日、または90日の期間にわたってトリアージと修復がどのように進行するかが表示されます。デフォルトの範囲は30日間です。

このファネルには最大4つのステージがあります。各ステージには、そのステージに到達した脆弱性の数が表示されます:

- **重大および高SAST脆弱性**: SASTによって検出された脆弱性。
- **正検知**: [SASTの誤検出判定](../vulnerabilities/false_positive_detection.md)によって正検知と確認された脆弱性。
- **AI生成マージリクエストによる脆弱性**: [エージェント型SAST脆弱性の修正](../vulnerabilities/agentic_vulnerability_resolution.md)によってマージリクエストが作成された脆弱性。
- **修正された脆弱性**: AIが作成したマージリクエストがマージされたことで修正された脆弱性。

30日、60日、または90日の期間でファネルを切り替えるには、時間枠セレクターを使用します。

![SASTトリアージと修復ファネル](img/sast_triage_and_remediation_funnel_v19_3.png)

最後の3つのステージでは、GitLab Duoを使用します。これらのステージにデータを入力するには:

- グループとそのプロジェクトでGitLab Duoをオンにします。
- [SASTの誤検出判定](../vulnerabilities/false_positive_detection.md)を設定します。
- [エージェント型SAST脆弱性の修正](../vulnerabilities/agentic_vulnerability_resolution.md)を設定します。

これらの機能のいずれかがオフになっている場合、ファネルでは影響を受けるステージが、どの機能をオンにする必要があるかを説明するメッセージに置き換えられます。このメッセージは、プロジェクトダッシュボードとグループダッシュボードで異なり、利用できない機能によっても異なります。

![SASTトリアージと修復ファネル（機能がオフの場合）](img/sast_triage_and_remediation_funnel_empty_state_v19_3.png)

### フィルターバーをダッシュボード全体に適用 {#filter-the-entire-dashboard}

結果は、次の2つのレベルでフィルタリングできます:

- **ダッシュボードのフィルター**: ダッシュボード全体に適用されます。これらのフィルターを使用すると、すべてのチャートが更新されます。
- **チャートとパネルのフィルター**: 表示しているチャートまたはパネルにのみ適用されます。

使用可能なダッシュボードフィルターは次のとおりです:

- **レポートの種類**: SAST、DAST、依存関係スキャンなどのスキャナーでフィルタリングします。
- **プロジェクト**: 結果を特定のプロジェクトに限定します。グループおよび組織のセキュリティダッシュボードで利用できます。

グループセキュリティダッシュボードでは、さらに次の項目でフィルタリングできます:

- **セキュリティ属性**: プロジェクトに適用されているセキュリティ属性でフィルタリングします。これには、ビジネスインパクト、アプリケーション、ビジネスユニット、インターネット公開、場所のカテゴリが含まれます。これらのフィルターは、**次のいずれか**演算子を使用して値を含めるか、**次のいずれでもない**演算子を使用して値を除外できます。セキュリティ属性を設定してプロジェクトに適用するには、[セキュリティ属性](../attributes/_index.md)を参照してください。

ダッシュボードフィルターの動作:

- フィルターは、ダッシュボード上のすべてのチャートとパネルにすぐに適用されます。
- 適用したフィルターは、削除しない限り、セッション中は引き続き適用されます。
- ダッシュボードから脆弱性レポートを開くと、アクティブなフィルターが脆弱性レポートに自動的に適用されます。

ダッシュボード全体にフィルターを適用するには:

1. ダッシュボードの上部にあるフィルターバーで、**結果をフィルタリング**を選択します。
1. ドロップダウンリストから、フィルタータイプを選択します。
1. 1つまたは複数のフィルター値を選択します。

### PDFとしてエクスポートする {#export-as-pdf}

{{< history >}}

- GitLab 18.10で`new_security_dashboard_pdf_export`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/224664)されました。デフォルトでは無効になっています。
- GitLab 18.11で[GitLab.com、GitLab Self-Managed、およびGitLab Dedicatedで有効](https://gitlab.com/gitlab-org/gitlab/-/issues/589201)になりました。
- GitLab 19.0で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/589201)になりました。機能フラグ`new_security_dashboard_pdf_export`は削除されました。

{{< /history >}}

セキュリティダッシュボードは、レポートやプレゼンテーションで使用するためにPDFとしてエクスポートできます。エクスポートには、アクティブなフィルターを含む、ダッシュボード内のすべてのチャートとパネルの現在の状態が反映されます。

ダッシュボードをPDFとしてエクスポートするには:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトまたはグループを見つけます。
1. 左側のサイドバーで、**安全** > **セキュリティダッシュボード**を選択します。
1. オプション。フィルターを適用して、エクスポートに含めるデータをカスタマイズします。
1. **PDF形式でエクスポート**を選択します。

## レガシーセキュリティダッシュボード {#legacy-security-dashboards}

{{< details >}}

- 提供形態: GitLab Self-Managed

{{< /details >}}

高度な脆弱性管理を有効にしていないGitLab Self-Managedのお客様は、最新のセキュリティダッシュボードにアクセスできません。この場合でも、レガシーセキュリティダッシュボードには引き続きアクセスできます。

セキュリティダッシュボードは、アプリケーションのセキュリティ対策状況を評価するために使用されます。GitLabには、プロジェクトで実行される[セキュリティスキャナー](../detect/_index.md)によって検出された脆弱性に関するメトリクス、評価、およびチャートのコレクションが用意されています。セキュリティダッシュボードには、次のデータが表示されます:

- グループ内のすべてのプロジェクトにおける30日、60日、または90日の期間にわたる脆弱性の傾向
- 各プロジェクトについて、脆弱性の重大度に基づいた文字グレード評価
- 過去365日以内に検出された脆弱性の合計数とその重大度

セキュリティダッシュボードのデータを使用して、セキュリティ対策状況を改善します。たとえば、365日間の傾向ビューでは、脆弱性が急増した日を確認できます。その日のコード変更を調査して根本原因分析を行い、今後の脆弱性を防ぐためのより優れたポリシーを構築します。

<i class="fa-youtube-play" aria-hidden="true"></i>概要については、[セキュリティダッシュボード - 高度なセキュリティテスト](https://www.youtube.com/watch?v=Uo-pDns1OpQ)を参照してください。

## レガシーダッシュボードの前提条件 {#prerequisites-for-the-legacy-dashboards}

セキュリティダッシュボードを表示するには、次の要件を満たしている必要があります:

- グループまたはプロジェクトのデベロッパーロールを持っていること。
- プロジェクトに少なくとも1つの[セキュリティスキャナー](../detect/_index.md)が設定されていること。
- プロジェクトの[デフォルトブランチ](../../project/repository/branches/default.md)でセキュリティスキャンが正常に実行されていること。
- プロジェクトで少なくとも1つの脆弱性が検出されていること。

> [!note]
> セキュリティダッシュボードには、[デフォルトブランチ](../../project/repository/branches/default.md)で最後に完了したパイプラインのスキャン結果が表示されます。ダッシュボードは、デフォルトブランチで実行され完了したパイプラインの結果で更新されます。これらには、マージされていない他のブランチのパイプラインで発見された脆弱性は含まれません。

## レガシーセキュリティダッシュボードを表示する {#viewing-the-legacy-security-dashboard}

セキュリティダッシュボードは、プロジェクト、グループ、およびセキュリティセンターの各レベルで表示できます。各ダッシュボードでは、セキュリティ対策状況をそれぞれ異なる視点から確認できます。

### プロジェクトセキュリティダッシュボード {#project-security-dashboard-1}

プロジェクトセキュリティダッシュボードには、特定のプロジェクトについて、最大365日間の履歴データとともに、時間の経過に伴って検出された脆弱性の合計数が表示されます。このダッシュボードでは、デフォルトブランチの未解決の脆弱性を履歴として確認できます。未解決の脆弱性とは、`Needs triage`または`Confirmed`ステータスの脆弱性のみを指します（`Dismissed`または`Resolved`の脆弱性は除外されます）。

プロジェクトのセキュリティダッシュボードを表示するには、次の手順に従います:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトを見つけます。
1. 左側のサイドバーで、**安全** > **セキュリティダッシュボード**を選択します。
1. 必要なものを絞り込んで検索します。
   - 重大度でチャートを絞り込むには、凡例名を選択します。
   - 特定の期間を表示するには、期間範囲ハンドル（{{< icon name="scroll-handle" >}}）を使用します。
   - チャートの特定領域を表示するには、一番左のアイコン（{{< icon name="marquee-selection" >}}）を選択し、チャート上をドラッグします。
   - 元の範囲にリセットするには、**選択を解除**（{{< icon name="redo" >}}）を選択します。

![プロジェクトセキュリティダッシュボード](img/project_security_dashboard_v16_6.png)

#### 脆弱性チャートをダウンロードする {#downloading-the-vulnerability-chart}

ドキュメント、プレゼンテーションなどで使用するために、プロジェクトセキュリティダッシュボードから脆弱性チャートの画像をダウンロードできます。脆弱性チャートの画像をダウンロードするには:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトを見つけます。
1. 左側のサイドバーで、**安全** > **セキュリティダッシュボード**を選択します。
1. **チャートを画像として保存**（{{< icon name="download" >}}）を選択します。

SVG形式で画像をダウンロードするように求められます。

### グループセキュリティダッシュボード {#group-security-dashboard-1}

グループセキュリティダッシュボードは、グループとそのサブグループ内のすべてのプロジェクトのデフォルトブランチで見つかった脆弱性の概要を示します。グループセキュリティダッシュボードには、以下が表示されます:

- 30日、60日、または90日の期間にわたる脆弱性の傾向
- グループ内の各プロジェクトについて、未解決の脆弱性のうち最も高い重大度に基づく文字グレード。文字グレードは、次の基準に従って割り当てられます:

| グレード | 説明                                     |
| ----- | ----------------------------------------------- |
| **F** | `critical`脆弱性が1件以上          |
| **D** | `high`または`unknown`脆弱性が1件以上 |
| **C** | 1つ以上の`medium`脆弱性            |
| **B** | 1つ以上の`low`脆弱性               |
| **A** | 脆弱性が0件                            |

グループセキュリティダッシュボードを表示するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティダッシュボード**を選択します。
1. **時間経過による脆弱性の推移**チャートにカーソルを合わせると、脆弱性の詳細が表示されます。
   - 脆弱性の傾向は、30日、60日、または90日の期間で表示できます（デフォルトは90日です）。
   - 90日を超える集計データを表示するには、[`VulnerabilitiesCountByDay` GraphQL API](../../../api/graphql/reference/_index.md#vulnerabilitiescountbyday)を使用します。GitLabは365日間データを保持します。

1. **プロジェクトのセキュリティステータス**セクションの矢印を選択すると、特定の文字グレード評価に該当するプロジェクトを確認できます:
   - プロジェクトで検出された、特定の重大度の脆弱性数を確認できます
   - プロジェクト名を選択すると、そのプロジェクトのセキュリティダッシュボードに直接アクセスできます

![グループセキュリティダッシュボード](img/group_security_dashboard_v16_6.png)

## バリューストリームダッシュボードにおける脆弱性のメトリクス {#vulnerability-metrics-in-the-value-streams-dashboard}

[バリューストリームダッシュボード](../../analytics/value_streams_dashboard.md)の比較パネルで利用できる追加の脆弱性メトリクスがあり、組織のソフトウエアデリバリーワークフローのコンテキストでセキュリティエクスポージャを理解するのに役立ちます。

## 関連トピック {#related-topics}

- [セキュリティセンター](../security_center/_index.md)
- [脆弱性レポート](../vulnerability_report/_index.md)
- [脆弱性ページ](../vulnerabilities/_index.md)
- [脆弱性を自動的に修正する](../policies/vulnerability_management_policy.md)
