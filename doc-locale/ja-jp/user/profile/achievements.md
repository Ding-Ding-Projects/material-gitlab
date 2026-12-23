---
stage: Software Supply Chain Security
group: Authentication
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: アチーブメント
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed

{{< /details >}}

{{< history >}}

- GitLab 15.10で`achievements`[機能フラグ](../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/113156)されました。デフォルトでは無効になっています。
- GitLab 19.2の[GitLab.com、GitLab Self-Managed、GitLab Dedicatedで有効](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/200774)になりました。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

アチーブメントは、GitLabでのアクティビティに対してユーザーを表彰するための仕組みです。ネームスペースのメンテナーまたはオーナーは、特定のコントリビュートに対するカスタムアチーブメントを作成できます。これらのアチーブメントをユーザーに付与したり、定義された基準に基づいて取り消したりできます。

ユーザーはアチーブメントを獲得し、さまざまなプロジェクトやグループへのコントリビュートをプロファイルでアピールできます。アチーブメントは、名前、説明、アバターで構成されます。

![ユーザープロファイルページのアチーブメント](img/user_profile_achievements_v15_11.png)

アチーブメントは、それを受け取ったユーザーと、アチーブメントを付与したネームスペースを表示できるユーザーにのみ表示されます。

予定されている作業の詳細については、[エピック9429](https://gitlab.com/groups/gitlab-org/-/epics/9429)を参照してください。ユースケースについて、エピックにコメントをお寄せください。

## アチーブメントの種類 {#types-of-achievement}

プログラム上、アチーブメントの作成、付与、取り消し、削除の方法は1つしかありません。

実際の運用では、次のようなアチーブメントを区別できます:

- 一度きりで取り消し不能。たとえば、「最初のコントリビュートがマージされました」というアチーブメント。
- 1回のみ付与され、取り消すことができる。たとえば、「コアチームメンバー」というアチーブメント。
- 複数回付与できる。たとえば、「今月のコントリビューター」というアチーブメント。

## グループのアチーブメントを表示する {#view-group-achievements}

グループで利用可能なすべてのアチーブメントと付与済みのアチーブメントを表示するには:

- `https://gitlab.com/groups/<group-path>/-/achievements`に移動します。

このページには、アチーブメントと、そのアチーブメントを付与されたメンバーのリストが表示されます。

## ユーザーのアチーブメントを表示する {#view-a-users-achievements}

ユーザーのプロファイルページで、そのユーザーのアチーブメントを表示できます。

前提条件: 

- ユーザープロファイルが公開されている必要があります。

ユーザーのアチーブメントを表示するには:

1. ユーザーのプロファイルページに移動します。
1. ユーザーのアバターの下に、アチーブメントが表示されます。
1. アチーブメントの詳細を表示するには、そのアチーブメントにカーソルを合わせます。次の情報が表示されます:

   - アチーブメントの名前
   - アチーブメントの説明
   - アチーブメントがユーザーに付与された日付
   - アチーブメントを付与したネームスペース（ユーザーがそのネームスペースのメンバーである場合、またはネームスペースが公開されている場合）

ユーザーのアチーブメントのリストを取得するには、[`user` GraphQL型](../../api/graphql/reference/_index.md#user)をクエリする。

`User.userAchievements`フィールドでは、オプションの`includeHidden`パラメータを受け入れます。`true`に設定すると、プロフィールで非表示になっているアチーブメントもレスポンスに含まれます。非表示のアチーブメントは、次のいずれかに該当する場合にのみ含まれます:

- リクエストしたユーザーと、リクエストの対象となるユーザーが同じである。
- リクエストしたユーザーが、アチーブメントが属するグループでメンテナーまたはオーナーロールを持っている。

```graphql
query {
  user(username: "<username>") {
    userAchievements(includeHidden: true) {
      nodes {
        achievement {
          name
          description
          avatarUrl
          namespace {
            fullPath
            name
          }
        }
      }
    }
  }
}
```

## アチーブメントを作成する {#create-an-achievement}

特定のコントリビュートに対して付与するカスタムアチーブメントを作成できます。

前提条件: 

- ネームスペースのメンテナーまたはオーナーロールが必要です。

アチーブメントを作成するには:

- UIで、次の操作を行います:
  1. [アチーブメントページ](#view-group-achievements)で、**新しいアチーブメント**を選択します。
  1. アチーブメントの名前を入力します。
  1. オプション。任意。説明を入力し、アチーブメントのアバターをアップロードします。
  1. **変更を保存**を選択します。

- GraphQL APIを使用して、[`achievementsCreate` GraphQLミューテーション](../../api/graphql/reference/_index.md#mutationachievementscreate)を呼び出す:

  ```graphql
  mutation achievementsCreate($file: Upload!) {
    achievementsCreate(
      input: {
        namespaceId: "gid://gitlab/Namespace/<namespace id>",
        name: "<name>",
        description: "<description>",
        avatar: $file}
    ) {
      errors
      achievement {
        id
        name
        description
        avatarUrl
      }
    }
  }
  ```

  アバターファイルを指定するには、`curl`を使用してミューテーションを呼び出します:

  ```shell
  curl "https://gitlab.com/api/graphql" \
    -H "Authorization: Bearer <your-pat-token>" \
    -H "Content-Type: multipart/form-data" \
    -F operations='{ "query": "mutation ($file: Upload!) { achievementsCreate(input: { namespaceId: \"gid://gitlab/Namespace/<namespace-id>\", name: \"<name>\", description: \"<description>\", avatar: $file }) { achievement { id name description avatarUrl } } }", "variables": { "file": null } }' \
    -F map='{ "0": ["variables.file"] }' \
    -F 0='@/path/to/your/file.jpg'
  ```

  成功すると、レスポンスでアチーブメントIDが返されます:

  ```shell
  {"data":{"achievementsCreate":{"achievement":{"id":"gid://gitlab/Achievements::Achievement/1","name":"<name>","description":"<description>","avatarUrl":"https://gitlab.com/uploads/-/system/achievements/achievement/avatar/1/file.jpg"}}}}
  ```

## アチーブメントを更新する {#update-an-achievement}

アチーブメントの名前、説明、アバターはいつでも変更できます。

前提条件: 

- ネームスペースのメンテナーまたはオーナーロールが必要です。

アチーブメントを更新するには、[`achievementsUpdate` GraphQLミューテーション](../../api/graphql/reference/_index.md#mutationachievementsupdate)を呼び出す。

```graphql
mutation achievementsUpdate($file: Upload!) {
  achievementsUpdate(
    input: {
      achievementId: "gid://gitlab/Achievements::Achievement/<achievement id>",
      name: "<new name>",
      description: "<new description>",
      avatar: $file}
  ) {
    errors
    achievement {
      id
      name
      description
      avatarUrl
    }
  }
}
```

## アチーブメントを付与 {#award-an-achievement}

{{< history >}}

- GitLab 19.0で受領者による承認が[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/227918)されました。

{{< /history >}}

ユーザーのコントリビュートを評価するために、アチーブメントを付与できます。ユーザーにアチーブメントを付与すると、そのユーザーにアチーブメントを受け入れるためのリンクを含むメール通知が送信されます。ユーザーが受け入れるまで、アチーブメントはプロファイルに表示されません。

受け入れるためのリンクは30日間有効です。期限が切れた後にアチーブメントを受け入れるには、[`userAchievementsUpdate` GraphQLミューテーション](#change-visibility-of-specific-achievements)を呼び出します。

前提条件: 

- ネームスペースのメンテナーまたはオーナーロールが必要です。

ユーザーにアチーブメントを付与するには、[`achievementsAward` GraphQLミューテーション](../../api/graphql/reference/_index.md#mutationachievementsaward)を呼び出す。

```graphql
mutation {
  achievementsAward(input: {
    achievementId: "gid://gitlab/Achievements::Achievement/<achievement id>",
    userId: "gid://gitlab/User/<user id>" }) {
    userAchievement {
      id
      achievement {
        id
        name
      }
      user {
        id
        username
      }
    }
    errors
  }
}
```

## アチーブメントを取り消す {#revoke-an-achievement}

ユーザーが付与基準を満たさなくなったと判断した場合、そのユーザーのアチーブメントを取り消すことができます。

前提条件: 

- ネームスペースのメンテナーまたはオーナーロールが必要です。

アチーブメントを取り消すには、[`achievementsRevoke` GraphQLミューテーション](../../api/graphql/reference/_index.md#mutationachievementsrevoke)を呼び出す。

```graphql
mutation {
  achievementsRevoke(input: {
    userAchievementId: "gid://gitlab/Achievements::UserAchievement/<user achievement id>" }) {
    userAchievement {
      id
      achievement {
        id
        name
      }
      user {
        id
        username
      }
      revokedAt
    }
    errors
  }
}
```

## 付与済みのアチーブメントを削除する {#delete-an-awarded-achievement}

誤ってユーザーにアチーブメントを付与した場合、そのアチーブメントを削除できます。

前提条件: 

- ネームスペースのオーナーロールが必要です。

付与されたアチーブメントを削除するには、[`userAchievementsDelete` GraphQLミューテーション](../../api/graphql/reference/_index.md#mutationuserachievementsdelete)を呼び出す。

```graphql
mutation {
  userAchievementsDelete(input: {
    userAchievementId: "gid://gitlab/Achievements::UserAchievement/<user achievement id>" }) {
    userAchievement {
      id
      achievement {
        id
        name
      }
      user {
        id
        username
      }
    }
    errors
  }
}
```

## アチーブメントを削除する {#delete-an-achievement}

アチーブメントが不要になったと判断した場合は削除できます。これにより、そのアチーブメントに関連する付与済みおよび取り消し済みのすべてのインスタンスが削除されます。

前提条件: 

- ネームスペースのメンテナーまたはオーナーロールが必要です。

アチーブメントを削除するには、[`achievementsDelete` GraphQLミューテーション](../../api/graphql/reference/_index.md#mutationachievementsdelete)を呼び出す。

```graphql
mutation {
  achievementsDelete(input: {
    achievementId: "gid://gitlab/Achievements::Achievement/<achievement id>" }) {
    achievement {
      id
      name
    }
    errors
  }
}
```

## アチーブメントを非表示にする {#hide-achievements}

プロファイルにアチーブメントを表示したくない場合は、表示をオプトアウトできます。これを行うには:

1. 右上隅で、アバターを選択します。
1. **プロファイルを編集**を選択します。
1. **主要設定**セクションで、**プロファイルにアチーブメントを表示する**チェックボックスをオフにします。
1. **プロファイル設定を更新**を選択します。

## 特定のアチーブメントの表示レベルを変更する {#change-visibility-of-specific-achievements}

{{< history >}}

- GitLab 17.3で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/161225)されました。

{{< /history >}}

すべてのアチーブメントをプロファイルに表示したくない場合は、特定のアチーブメントの表示レベルを変更できます。

アチーブメントの1つを非表示にするには、[`userAchievementsUpdate` GraphQLミューテーション](../../api/graphql/reference/_index.md#mutationuserachievementsupdate)を呼び出す。

```graphql
mutation {
  userAchievementsUpdate(input: {
    userAchievementId: "gid://gitlab/Achievements::UserAchievement/<user achievement id>"
    showOnProfile: false
  }) {
    userAchievement {
      id
      showOnProfile
    }
    errors
  }
}
```

いずれかのアチーブメントを再度表示するには、`showOnProfile`引数の値に`true`を指定し、同じミューテーションを呼び出します。

## アチーブメントを並べ替える {#reorder-achievements}

デフォルトでは、プロファイルのアチーブメントは付与日の昇順で表示されます。

アチーブメントの順序を変更するには、優先順位付けされたすべてのアチーブメントの順序付きリストを指定して、[`userAchievementPrioritiesUpdate` GraphQLミューテーション](../../api/graphql/reference/_index.md#mutationuserachievementprioritiesupdate)を呼び出す。

```graphql
mutation {
  userAchievementPrioritiesUpdate(input: {
    userAchievementIds: ["gid://gitlab/Achievements::UserAchievement/<first user achievement id>", "gid://gitlab/Achievements::UserAchievement/<second user achievement id>"],
    }) {
    userAchievements {
      id
      priority
    }
    errors
  }
}
```
