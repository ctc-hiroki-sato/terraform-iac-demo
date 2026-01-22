# AWS 三層構造 Webアプリケーション - Terraform構築

## 概要

このTerraformコードは、以下の構成のAWS環境を自動構築します。

```
[ブラウザ]
    ↓ HTTP (80)
[EC2 - Web/APサーバ]
    │  Apache (リバースプロキシ)
    │      ↓ (127.0.0.1:8000)
    │  Gunicorn (APサーバ)
    │      ↓
    │  Flask (Webフレームワーク)
    ↓ MySQL (3306)
[RDS - DBサーバ]
    MySQL 8.0
```

## 構成図

```
VPC (10.0.0.0/16)
├── Public Subnet (10.0.1.0/24) - ap-northeast-1a
│   └── EC2 (t2.micro)
│       ├── Apache (httpd)
│       ├── Gunicorn
│       └── Flask
│
├── Private Subnet 1 (10.0.2.0/24) - ap-northeast-1a
│   └── RDS (MySQL 8.0)
│
└── Private Subnet 2 (10.0.3.0/24) - ap-northeast-1c
    └── (RDSサブネットグループ用)
```

## ファイル構成

```
terraform-aws/
├── providers.tf          # Terraform/AWSプロバイダー設定
├── variables.tf          # 変数定義
├── network.tf            # VPC、サブネット、IGW、ルートテーブル
├── security_groups.tf    # セキュリティグループ
├── ec2.tf                # EC2インスタンス、キーペア
├── rds.tf                # RDS、サブネットグループ、パラメータグループ
├── outputs.tf            # 出力値
├── terraform.tfvars.example  # 変数値サンプル
└── README.md             # このファイル
```

## 事前準備

1. **AWS CLIのインストールと設定**
   ```bash
   aws configure
   ```

2. **Terraformのインストール**
   ```bash
   # macOS (Homebrew)
   brew install terraform

   # その他の環境
   # https://developer.hashicorp.com/terraform/downloads
   ```

## 使用方法

### 1. 変数ファイルの準備

```bash
cp terraform.tfvars.example terraform.tfvars
```

`terraform.tfvars`を編集し、`db_password`を設定してください。

### 2. Terraformの初期化

```bash
terraform init
```

### 3. 実行計画の確認

```bash
terraform plan
```

### 4. インフラの構築

```bash
terraform apply
```

確認メッセージが表示されたら `yes` を入力。

### 5. SSH秘密鍵の保存

```bash
terraform output -raw private_key_pem > webapp-keypair.pem
chmod 400 webapp-keypair.pem
```

### 6. 動作確認

Terraform完了後、出力されたEC2のパブリックIPにブラウザでアクセス:
```
http://<EC2_PUBLIC_IP>
```

## 構築後の設定

### RDS接続情報の設定

EC2にSSH接続し、GunicornサービスにDB情報を設定:

```bash
# SSH接続
ssh -i webapp-keypair.pem ec2-user@<EC2_PUBLIC_IP>

# サービスファイルを編集
sudo vi /etc/systemd/system/webapp.service
```

以下の行のコメントを外し、RDS情報を設定:
```ini
Environment="DB_HOST=<RDSエンドポイント>"
Environment="DB_USER=admin"
Environment="DB_PASSWORD=<パスワード>"
Environment="DB_NAME=appdb"
```

サービスを再起動:
```bash
sudo systemctl daemon-reload
sudo systemctl restart webapp
```

### DB接続テスト

ブラウザで以下にアクセス:
```
http://<EC2_PUBLIC_IP>/db
```

### SSH接続元IPの制限（推奨）

`security_groups.tf`のSSHインバウンドルールを編集:
```hcl
ingress {
  description = "SSH from specific IP"
  from_port   = 22
  to_port     = 22
  protocol    = "tcp"
  cidr_blocks = ["YOUR_IP/32"]  # あなたのIPに変更
}
```

変更を適用:
```bash
terraform apply
```

## リソースの削除

```bash
terraform destroy
```

## 注意事項

- このコードは検証用です。本番環境では以下を検討してください:
  - RDSのマルチAZ有効化
  - RDSの削除保護有効化
  - SSHの接続元IP制限
  - HTTPS（SSL/TLS）の設定
  - CloudWatchによる監視
  - バックアップ戦略の見直し

## トラブルシューティング

### Webページが表示されない
```bash
# EC2にSSH接続して確認
sudo systemctl status httpd
sudo systemctl status webapp
sudo tail -f /var/log/httpd/error_log
```

### DB接続エラー
```bash
# EC2からRDSへの接続テスト
mysql -h <RDSエンドポイント> -u admin -p

# セキュリティグループの確認
aws ec2 describe-security-groups --group-ids <RDS_SG_ID>
```
