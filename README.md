# Claude Code コストモニタリング CDK

## まず最初に（役割別のコスト管理手順）

- チーム管理者（Admin）
  - Billingで「IAMユーザーとロールによる請求情報へのアクセス」を有効化
  - Cost allocation tags で `Owner`, `App`, `Environment` を有効化（有効化以降のデータに反映）
  - 各メンバーの「アプリケーション推論プロファイル」を発行し、上記タグを付与（このCDKで一括発行が推奨）
    - 例: `./scripts/deploy-for-team.sh "alice,bob,charlie" <aws-profile> <region>`
  - 各メンバーへ「自分の推論プロファイルARN」を配布
  - 任意（推奨）：各人は自分の推論プロファイルARNへの `bedrock-runtime:InvokeModel*` のみ許可するIAMポリシーを付与

- チームメンバー（User）
  - 受け取った推論プロファイルARNで環境設定
    ```bash
    export CLAUDE_CODE_USE_BEDROCK=1
    export ANTHROPIC_MODEL=<配布された application-inference-profile ARN>
    export AWS_REGION=<your-region>
    export AWS_PROFILE=<your-aws-profile>
    ```
  - Claude Code で `/status` でARNを確認、`/cost` で概算を確認（正式な課金は Cost Explorer、タグ=Owner/App。最大24h遅延）
  - 動作確認: `./scripts/verify-cost-monitoring.sh <username> <aws-profile> <region>`

## 今回の実装内容

### ✅ 実装したもの
- **個人用アプリケーション推論プロファイル作成** - ユーザー別のBedrockアクセス制御
- **コスト配賦タグ** - Owner（ユーザー）、App（アプリケーション）、Environment（環境）での費用追跡
- **CDKによるInfrastructure as Code** - 再現可能なインフラストラクチャ管理
- **マルチユーザー対応** - チーム全体への一括デプロイ機能
- **自動検証スクリプト** - 設定の正常性確認ツール
- **IAMポリシー** - 最小権限でのセキュアなアクセス制御
- **環境変数自動設定** - Claude Codeの設定ファイル更新

### ❌ 実装しなかったもの
- **AWS Cost Explorerダッシュボードの自動作成** - 手動設定が必要
- **コストアラートの自動設定** - AWS Budgetsは手動で設定
- **CloudWatchダッシュボード** - メトリクス監視は別途設定
- **複数リージョン対応** - 現在は単一リージョンのみ
- **モデル別の細かい制御** - Claude Sonnet 4のみに特化
- **使用量制限（クォータ）** - 個人別の使用量上限設定なし

## 概要

[Pepabo社のコストモニタリング戦略](https://zenn.dev/pepabo/articles/d2b37e19ca61da)に基づき、AWS Bedrock Application Inference Profilesを使ったClaude Codeのコスト監視とガバナンスを実現します。

### 主な機能
- **ユーザー別アプリケーション推論プロファイル** - 個人特定可能なClaude Codeアクセス
- **詳細な請求分析のためのコスト配賦タグ** - AWS Cost Explorerでの費用追跡
- **セキュアな最小権限IAMポリシー** - 必要最小限のアクセス権限
- **再現可能なデプロイのためのInfrastructure as Code** - CDKによる管理

## クイックスタート

### 前提条件
- AWS CLI v2（SSO設定済み）
- Node.js と npm
- CDK v2インストール済み（`npm install -g aws-cdk`）
- `jq`（JSONパーサー、デプロイスクリプト用）

### 個人用セットアップ
```bash
# 依存関係のインストール
npm install

# 単一ユーザー向けデプロイ
./scripts/deploy-for-user.sh <username> [aws-profile] [region]

# 例：
./scripts/deploy-for-user.sh alice my-aws-profile us-west-2
```

### チーム用セットアップ
```bash
# 複数ユーザー向けデプロイ
./scripts/deploy-for-team.sh "user1,user2,user3" [aws-profile] [region]

# 例：
./scripts/deploy-for-team.sh "alice,bob,charlie" my-aws-profile us-west-2
```

### 手動デプロイ
```bash
# cdk.context.jsonでユーザー設定後：
npm install
npx cdk bootstrap --profile your-profile
npx cdk deploy --profile your-profile
```

## セットアップ検証

デプロイ後、設定を検証してください：

```bash
# コストモニタリングが正しく設定されているかチェック
./scripts/verify-cost-monitoring.sh <username> [aws-profile] [region]

# 例：
./scripts/verify-cost-monitoring.sh alice my-aws-profile us-west-2
```

### 検証項目
- ✅ アプリケーション推論プロファイルが存在し、アクティブ
- ✅ 適切なコスト配賦タグが適用されている
- ✅ 環境変数が設定されている
- ✅ APIアクセスが動作している

## プロジェクト構成

```
├── lib/
│   └── claude-code-cost-monitoring-cdk-stack.ts  # メインCDKスタック（マルチユーザー対応）
├── bin/
│   └── claude-code-cost-monitoring-cdk.ts        # CDKアプリエントリーポイント
├── scripts/
│   ├── verify-cost-monitoring.sh                 # 検証スクリプト
│   ├── deploy-for-user.sh                        # 単一ユーザーデプロイ
│   └── deploy-for-team.sh                        # マルチユーザーデプロイ
├── cdk.context.json                              # 設定ファイル
└── README.md                                     # このファイル
```



## CDKコマンド

* `npm run build`   - TypeScriptをJavaScriptにコンパイル
* `npm run watch`   - 変更を監視してコンパイル
* `npm run test`    - Jestユニットテストを実行
* `npx cdk deploy`  - このスタックをAWSアカウント/リージョンにデプロイ
* `npx cdk diff`    - デプロイ済みスタックと現在の状態を比較
* `npx cdk synth`   - 合成されたCloudFormationテンプレートを出力
* `npx cdk destroy` - デプロイされたスタックを削除

## 設定方法

### 方法1: 設定ファイル（推奨）
`cdk.context.json`を編集：
```json
{
  "userList": ["alice", "bob", "charlie"],
  "appName": "ClaudeCode",
  "environment": "production",
  "sourceModelId": "us.anthropic.claude-sonnet-4-20250514-v1:0"
}
```

### 方法2: CDKパラメータ
```bash
npx cdk deploy --parameters UserName=alice
```

### 方法3: プログラム的設定
`bin/claude-code-cost-monitoring-cdk.ts`のスタックコンストラクタを変更：
```typescript
new ClaudeCodeCostMonitoringCdkStack(app, 'ClaudeCodeCostMonitoringCdkStack', {
  userList: ['alice', 'bob', 'charlie'],
  appName: 'MyApp',
  environment: 'production'
});
```

## コスト分析・監視

### AWS Cost Explorer
タグでフィルタリングしてコストを追跡：
- **Ownerタグ** - ユーザー別コスト（`Owner: alice`、`Owner: bob`など）
- **Appタグ** - アプリケーション全体のコスト（`App: ClaudeCode`）
- **Environmentタグ** - 開発/ステージング/本番環境の分離



## テスト結果

✅ **API テスト成功**：
- 入力トークン: 8
- 出力トークン: 10
- モデル応答: "Hello! How can I help you today?"



## ユーザー環境設定

デプロイ後、各ユーザーは環境を設定する必要があります：

1. **推論プロファイルARNを取得** - CDK出力から各ユーザーのARNを確認
2. **環境変数を設定** - シェルプロファイル（`~/.zshrc`、`~/.bashrc`など）に追加：

```bash
export CLAUDE_CODE_USE_BEDROCK=1
export ANTHROPIC_MODEL=<your-inference-profile-arn>
export AWS_REGION=us-west-2
export AWS_PROFILE=<your-aws-profile>
```

3. **設定を検証**：
```bash
./scripts/verify-cost-monitoring.sh <username> <aws-profile> <region>
```



## トラブルシューティング

### よくある問題

1. **ユーザーがプロファイルにアクセスできない**
   - 環境変数が正しく設定されているか確認
   - AWSプロファイルに必要な権限があるか確認
   - 検証スクリプトを実行

2. **Cost Explorerにコストが表示されない**
   - 請求データが表示されるまで24時間待機
   - 推論プロファイルにタグが適切に適用されているか確認
   - Cost Explorerフィルタを確認

3. **デプロイが失敗する**
   - CDKブートストラップが完了しているか確認
   - LambdaとIAMリソースのAWS権限を確認
   - 推論プロファイル名が一意か確認

### 検証方法

検証スクリプトを使用してください：
```bash
./scripts/verify-cost-monitoring.sh <username> <aws-profile> <region>
```

## 参考資料

- [Pepabo Zenn記事](https://zenn.dev/pepabo/articles/d2b37e19ca61da) - 元のコストモニタリング戦略
- [AWS Bedrock Inference Profiles ドキュメント](https://docs.aws.amazon.com/bedrock/latest/userguide/inference-profiles.html)
- [AWS CDK ドキュメント](https://docs.aws.amazon.com/cdk/)

---

**ステータス**: ✅ 完了 - Claude Codeで本番使用準備完了！