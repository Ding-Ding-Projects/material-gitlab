---
stage: Application Security Testing
group: Secret Detection
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: GitLabがトークンの取り消しやパートナーへの通知によって、流出したシークレットに自動的に対応する仕組みについて説明します。また、ベンダーがパートナーAPIを通じて連携する方法についても説明します。
title: 流出したシークレットへの自動対応
---

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

GitLabシークレット検出は、特定の種類の流出したシークレットを検出すると自動的に対応します。自動対応では、次のことが可能です:

- シークレットを自動的に失効させます。
- シークレットを発行したパートナーに通知します。パートナーは、シークレットを失効させたり、そのオーナーに通知したり、その他の方法で不正利用を防いだりできます。

## サポートされているシークレットの種類とアクション {#supported-secret-types-and-actions}

GitLabは、次の種類のシークレットに対する自動対応をサポートしています:

| シークレットの種類 | 実行されるアクション | GitLab.comでのサポート | GitLab Self-Managedでのサポート |
| ----- | --- | --- | --- |
| GitLabの[パーソナルアクセストークン](../../profile/personal_access_tokens.md) | トークンを即座に失効させ、オーナーにメールを送信します。[^supported-personal-access] | ✅ | ✅ |
| Amazon Web Services（AWS）の[IAMアクセスキー](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_access-keys.html) | AWSに通知します。 | ✅ | ⚙ |
| Google Cloudの[サービスアカウントキー](https://cloud.google.com/iam/docs/best-practices-for-managing-service-account-keys)、[APIキー](https://cloud.google.com/docs/authentication/api-keys)、[OAuthクライアントシークレット](https://support.google.com/cloud/answer/6158849#rotate-client-secret) | Google Cloudに通知します。 | ✅ | ⚙ |
| Postmanの[APIキー](https://learning.postman.com/docs/developer/postman-api/authentication/) | Postmanに通知します。Postmanは[キーのオーナーに通知](https://learning.postman.com/docs/administration/managing-your-team/secret-scanner/#protect-postman-api-keys-in-gitlab)します。 | ✅ | ⚙ |

[^supported-personal-access]: `gitlab_personal_access_token`、`gitlab_personal_access_token_routable`、`gitlab_personal_access_token_routable_versioned`の[検出ルール](https://gitlab.com/gitlab-org/security-products/secret-detection/secret-detection-rules/-/blob/3204c843e960cec1b26a6cf8f95f609c68400de8/rules/mit/gitlab/gitlab.toml)でサポートされています。

**記号の凡例**:

- ✅ - デフォルトで利用可能
- ⚙ - トークン失効APIを使用した手動でのインテグレーションが必要

## 機能の可用性 {#feature-availability}

認証情報は、シークレット検出によって次の条件で検出された場合にのみ、後処理されます:

- 公開プロジェクト。認証情報が公開されると、脅威が高まるためです。非公開プロジェクトへの対応拡大については、[イシュー391379](https://gitlab.com/gitlab-org/gitlab/-/issues/391379)で検討されています。
- GitLab Ultimateを使用するプロジェクト。技術的な理由によるものです。すべてのプランへの対応拡大については、[イシュー391763](https://gitlab.com/gitlab-org/gitlab/-/issues/391763)で追跡されています。

## トークンの自動失効を有効にする {#turn-on-automatic-token-revocation}

GitLab.comでは、トークンの自動失効がデフォルトで有効になっているため、アクションは不要です。

GitLab Self-ManagedとGitLab Dedicatedでは、管理者が`secret_detection_token_revocation_enabled`を`true`に設定して有効にする必要があります。この設定にはUIがないため、[アプリケーション設定API](../../../api/settings.md)または[Railsコンソール](../../../administration/operations/rails_console.md)を使用して設定する必要があります。

{{< tabs >}}

{{< tab title="API" >}}

管理者アクセストークンを使用して、[アプリケーション設定API](../../../api/settings.md)にアクセスします。

現在の設定値を確認するには、レスポンス内の`secret_detection_token_revocation_enabled`フィールドを確認します:

```shell
curl --header "PRIVATE-TOKEN: <your_admin_access_token>" \
  --url "https://gitlab.example.com/api/v4/application/settings"
```

この設定を有効にするには:

```shell
curl --request PUT \
  --header "PRIVATE-TOKEN: <your_admin_access_token>" \
  --data "secret_detection_token_revocation_enabled=true" \
  --url "https://gitlab.example.com/api/v4/application/settings"
```

{{< /tab >}}

{{< tab title="Railsコンソール" >}}

[Railsコンソールセッション](../../../administration/operations/rails_console.md#starting-a-rails-console-session)を開きます。

現在の設定値を確認するには:

```ruby
::Gitlab::CurrentSettings.secret_detection_token_revocation_enabled?
```

この設定を有効にするには:

```ruby
::Gitlab::CurrentSettings.update!(secret_detection_token_revocation_enabled: true)
```

{{< /tab >}}

{{< /tabs >}}

## 高レベルアーキテクチャ {#high-level-architecture}

この図は、GitLabアプリケーションで後処理フックがシークレットを失効させる仕組みを示しています:

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
sequenceDiagram
accTitle: Architecture diagram
accDescr: How a post-processing hook revokes a secret in the GitLab application.

    autonumber
    GitLab Rails-->+GitLab Rails: gl-secret-detection-report.json
    GitLab Rails->>+GitLab Sidekiq: StoreScansService
    GitLab Sidekiq-->+GitLab Sidekiq: ScanSecurityReportSecretsWorker
    GitLab Sidekiq-->+GitLab token revocation API: GET revocable keys types
    GitLab token revocation API-->>-GitLab Sidekiq: OK
    GitLab Sidekiq->>+GitLab token revocation API: POST revoke revocable keys
    GitLab token revocation API-->>-GitLab Sidekiq: ACCEPTED
    GitLab token revocation API-->>+Partner API: revoke revocable keys
    Partner API-->>+GitLab token revocation API: ACCEPTED
```

1. シークレット検出ジョブを含むパイプラインが完了し、スキャンレポートが生成されます（**1**）。
1. サービスクラスがレポートを処理し（**2**）、トークンの失効が可能であれば非同期ワーカーをスケジュールします。
1. 非同期ワーカー（**3**）は、外部にデプロイされたHTTPサービス（**4**と**5**）と通信し、自動的に失効させることができるシークレットの種類を判断します。
1. ワーカーは、検出されたシークレットのうち、GitLabトークン失効APIで失効させることができるもののリストを送信します（**6**と**7**）。
1. GitLabトークン失効APIは、失効可能な各トークンをそれぞれのベンダーの[パートナーAPI](#implement-a-partner-api)に送信します（**8**と**9**）。

## 流出した認証情報の通知に関するパートナープログラム {#partner-program-for-leaked-credential-notifications}

GitLab.com上の公開リポジトリでパートナーが発行した認証情報が流出した場合、GitLabはそのパートナーに通知します。クラウド製品やSaaS製品を運用しており、これらの通知の受信にご興味がある場合は、[エピック4944](https://gitlab.com/groups/gitlab-org/-/epics/4944)で詳細をご確認ください。パートナーは、GitLabトークン失効APIから呼び出される[パートナーAPIを実装する](#implement-a-partner-api)必要があります。

### パートナーAPIを実装する {#implement-a-partner-api}

パートナーAPIはGitLabトークン失効APIと連携し、流出したトークンの失効リクエストを受信して処理します。このサービスは、公開アクセスが可能で、冪等性が確保され、レート制限が設定されたHTTP APIである必要があります。

サービスへのリクエストには、1つ以上の流出したトークンと、リクエスト本文の署名を含むヘッダーが含まれる場合があります。GitLabからの正当なリクエストであることを証明するために、この署名を使用して受信リクエストを検証することを強く推奨します。次の図は、流出したトークンを受信、検証、失効させるために必要な手順を詳しく示しています:

```mermaid
%%{init: { "fontFamily": "GitLab Sans" }}%%
sequenceDiagram
accTitle: Partner API data flow
accDescr: How a partner API should receive and respond to leaked token revocation requests.

    autonumber
    GitLab token revocation API-->>+Partner API: Send new leaked credentials
    Partner API-->>+GitLab public keys endpoint: Get active public keys
    GitLab public keys endpoint-->>+Partner API: One or more public keys
    Partner API-->>+Partner API: Verify request is signed by GitLab
    Partner API-->>+Partner API: Respond to leaks
    Partner API-->>+GitLab token revocation API: HTTP status
```

1. GitLabトークン失効APIは、パートナーAPIに[失効リクエスト](#revocation-request)を送信します（**1**）。このリクエストには、公開キーの識別子とリクエスト本文の署名を含むヘッダーが含まれます。
1. パートナーAPIは、GitLabに[公開キー](#public-keys-endpoint)のリストをリクエストします（**2**）。キーローテーションが行われた場合、レスポンス（**3**）に複数の公開キーが含まれることがあるため、リクエストヘッダー内の識別子を使用して絞り込む必要があります。
1. パートナーAPIは、公開キー（**4**）を使用して、実際のリクエスト本文に対する[署名を検証](#verifying-the-request)します。
1. パートナーAPIは、流出したトークンを処理します。この処理には、自動失効が含まれる場合があります（**5**）。
1. パートナーAPIは、適切なHTTPステータスコードを使用して、GitLabトークン失効APIに応答します（**6**）:
   - 成功を示すレスポンスコード（HTTP 200～299）は、パートナーがリクエストを受信して処理したことを示します。
   - エラーコード（HTTP 400以上）が返された場合、GitLabトークン失効APIはリクエストを再試行します。

#### 失効リクエスト {#revocation-request}

このJSONスキーマドキュメントは、失効リクエストの本文を説明しています:

```json
{
    "type": "array",
    "items": {
        "description": "A leaked token",
        "type": "object",
        "properties": {
            "type": {
                "description": "The type of token. This is vendor-specific and can be customized to suit your revocation service",
                "type": "string",
                "examples": [
                    "my_api_token"
                ]
            },
            "token": {
                "description": "The substring that was matched by the secret detection analyzer. In most cases, this is the entire token itself",
                "type": "string",
                "examples": [
                    "XXXXXXXXXXXXXXXX"
                ]
            },
            "url": {
                "description": "The URL to the raw source file hosted on GitLab where the leaked token was detected",
                "type": "string",
                "examples": [
                    "https://gitlab.example.com/some-repo/-/raw/abcdefghijklmnop/compromisedfile1.java"
                ]
            }
        }
    }
}
```

例: 

```json
[{"type": "my_api_token", "token": "XXXXXXXXXXXXXXXX", "url": "https://example.com/some-repo/-/raw/abcdefghijklmnop/compromisedfile1.java"}]
```

この例では、シークレット検出によって`my_api_token`のインスタンスが流出したことが判明しています。トークンの値に加えて、流出したトークンを含むファイルのrawコンテンツにアクセスできる公開URLが提供されます。

リクエストには、次の2つの特別なヘッダーが含まれています:

| ヘッダー | タイプ | 説明 |
|--------|------|-------------|
| `Gitlab-Public-Key-Identifier` | 文字列 | このリクエストの署名に使用されたキーペアの固有識別子。主にキーローテーションを容易にするために使用されます。 |
| `Gitlab-Public-Key-Signature` | 文字列 | リクエスト本文の署名をBase64でエンコードしたもの。 |

これらのヘッダーとGitLab公開キーエンドポイントを使用して、失効リクエストがGitLabからの正当なリクエストであることを検証できます。

#### 公開キーエンドポイント {#public-keys-endpoint}

GitLabは、失効リクエストの検証に使用する公開キーを取得するための、公開アクセス可能なエンドポイントを維持しています。このエンドポイントはリクエストに応じて提供されます。

次のJSONスキーマドキュメントは、公開キーエンドポイントのレスポンス本文を説明しています:

```json
{
    "type": "object",
    "properties": {
        "public_keys": {
            "description": "An array of public keys managed by GitLab used to sign token revocation requests.",
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "key_identifier": {
                        "description": "A unique identifier for the keypair. Match this against the value of the Gitlab-Public-Key-Identifier header",
                        "type": "string"
                    },
                    "key": {
                        "description": "The value of the public key",
                        "type": "string"
                    },
                    "is_current": {
                        "description": "Whether the key is currently active and signing new requests",
                        "type": "boolean"
                    }
                }
            }
        }
    }
}
```

例: 

```json
{
    "public_keys": [
        {
            "key_identifier": "6917d7584f0fa65c8c33df5ab20f54dfb9a6e6ae",
            "key": "-----BEGIN PUBLIC KEY-----\nMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEN05/VjsBwWTUGYMpijqC5pDtoLEf\nuWz2CVZAZd5zfa/NAlSFgWRDdNRpazTARndB2+dHDtcHIVfzyVPNr2aznw==\n-----END PUBLIC KEY-----\n",
            "is_current": true
        }
    ]
}
```

#### リクエストを検証する {#verifying-the-request}

上記のAPIレスポンスから取得した対応する公開キーを使用して、`Gitlab-Public-Key-Signature`ヘッダーの署名をリクエスト本文と照合することで、失効リクエストが正当なものであるかを確認できます。署名の生成には、SHA256によるハッシュ化を使用した[ECDSA](https://en.wikipedia.org/wiki/Elliptic_Curve_Digital_Signature_Algorithm)を採用しています。生成された署名はBase64でエンコードされ、ヘッダーの値として設定されます。

次のPythonスクリプトは、署名を検証する方法を示しています。暗号処理には、広く使用されている[pyca/cryptography](https://cryptography.io/en/latest/)モジュールを使用します:

```python
import hashlib
import base64
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.serialization import load_pem_public_key
from cryptography.hazmat.primitives.asymmetric import ec

public_key = str.encode("")      # obtained from the public keys endpoint
signature_header = ""            # obtained from the `Gitlab-Public-Key-Signature` header
request_body = str.encode(r'')   # obtained from the revocation request body

pk = load_pem_public_key(public_key)
decoded_signature = base64.b64decode(signature_header)

pk.verify(decoded_signature, request_body, ec.ECDSA(hashes.SHA256()))  # throws if unsuccessful

print("Signature verified!")
```

主な手順は次のとおりです:

1. 使用する暗号ライブラリに適した形式で公開キーを読み込みます。
1. `Gitlab-Public-Key-Signature`ヘッダーの値をBase64でデコードします。
1. SHA256によるハッシュ化を使用したECDSAを指定し、デコードした署名とリクエスト本文を照合して検証します。
