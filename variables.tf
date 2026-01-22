# =============================================================================
# 変数定義
# =============================================================================
# このファイルでは、Terraformで使用する変数を定義します。
# 変数を使うことで、環境ごとに異なる値を簡単に切り替えられます。
#
# 【変数の設定方法（優先順位順）】
#   1. コマンドライン: terraform apply -var="db_password=xxxx"
#   2. 変数ファイル: terraform.tfvars または *.auto.tfvars
#   3. 環境変数: TF_VAR_db_password=xxxx
#   4. このファイルの default 値
#
# 【変数ブロックの構成要素】
#   - description: 変数の説明（ドキュメント用、terraform plan時にも表示）
#   - type: データ型（string, number, bool, list, map, object等）
#   - default: デフォルト値（設定しない場合、実行時に入力を求められる）
#   - sensitive: trueにすると、出力やログでマスク表示される（パスワード等に使用）
# =============================================================================

# -----------------------------------------------------------------------------
# 基本設定
# -----------------------------------------------------------------------------

# AWSリージョン
# リソースを作成するAWSの地域を指定します
# 主なリージョン:
#   - ap-northeast-1: 東京（日本向けサービスに最適）
#   - ap-northeast-3: 大阪
#   - us-east-1: バージニア北部（最も多くのサービスが利用可能）
#   - us-west-2: オレゴン
variable "aws_region" {
  description = "AWSリージョン"
  type        = string
  default     = "ap-northeast-1"  # 東京リージョン
}

# プロジェクト名
# 全リソース名のプレフィックスとして使用されます
# 例: webapp-vpc, webapp-ec2-sg, webapp-mysql など
# 複数環境を作る場合は "webapp-dev", "webapp-prod" のように分けると管理しやすい
variable "project_name" {
  description = "プロジェクト名（リソース名のプレフィックスに使用）"
  type        = string
  default     = "terra-test-sato"
}

# -----------------------------------------------------------------------------
# ネットワーク設定
# -----------------------------------------------------------------------------

# VPCのCIDRブロック
# VPC全体で使用するIPアドレス範囲を指定します
# /16 = 65,536個のIPアドレスが使用可能（10.0.0.0 〜 10.0.255.255）
#
# 【CIDRブロックとは】
#   IPアドレスの範囲を表す記法。/の後の数字が小さいほど範囲が広い
#   - /16 = 65,536 IPs （大規模VPC向け）
#   - /24 = 256 IPs    （サブネット向け）
#   - /32 = 1 IP       （単一ホスト）
variable "vpc_cidr" {
  description = "VPCのCIDRブロック"
  type        = string
  default     = "172.60.0.0/16"
}

# パブリックサブネットのCIDRブロック
# インターネットからアクセス可能なサブネット（EC2を配置）
# /24 = 256個のIPアドレス（実際に使えるのは251個、5個はAWS予約）
variable "public_subnet_cidr" {
  description = "パブリックサブネットのCIDRブロック"
  type        = string
  default     = "172.60.1.0/24"  # 172.60.1.0 〜 172.60.1.255
}

# プライベートサブネットのCIDRブロック（リスト型）
# インターネットから直接アクセスできないサブネット（RDSを配置）
#
# 【なぜ2つ必要か】
#   RDSのサブネットグループは、異なるAZに最低2つのサブネットが必要
#   これは高可用性（マルチAZ）構成のための要件です
variable "private_subnet_cidrs" {
  description = "プライベートサブネットのCIDRブロック（RDS用に2つ必要）"
  type        = list(string)  # 文字列のリスト型
  default     = ["172.60.2.0/24", "172.60.3.0/24"]
}

# アベイラビリティゾーン（AZ）
# AZはリージョン内の独立したデータセンター群
# 異なるAZにリソースを分散させることで、障害に強い構成になります
#
# 東京リージョンのAZ:
#   - ap-northeast-1a
#   - ap-northeast-1c
#   - ap-northeast-1d
# ※ ap-northeast-1b は新規アカウントでは使用不可の場合あり
variable "availability_zones" {
  description = "使用するアベイラビリティゾーン"
  type        = list(string)
  default     = ["ap-northeast-1a", "ap-northeast-1c"]
}

# -----------------------------------------------------------------------------
# EC2設定
# -----------------------------------------------------------------------------

# EC2インスタンスタイプ
# サーバーのスペック（CPU、メモリ）を決定します
#
# 【主なインスタンスタイプ】
#   - t2.micro:  1 vCPU, 1 GB RAM  （無料枠対象、検証用）
#   - t2.small:  1 vCPU, 2 GB RAM
#   - t2.medium: 2 vCPU, 4 GB RAM
#   - t3.micro:  2 vCPU, 1 GB RAM  （t2より新しく高性能）
#
# 【命名規則】
#   t = ファミリー（汎用）
#   2 = 世代
#   micro = サイズ
variable "ec2_instance_type" {
  description = "EC2インスタンスタイプ"
  type        = string
  default     = "t3.small"  # 2 vCPU, 2 GB RAM（t2より新世代で高性能）
}

# -----------------------------------------------------------------------------
# RDS（データベース）設定
# -----------------------------------------------------------------------------

# RDSインスタンスクラス
# データベースサーバーのスペックを決定します
#
# 【主なインスタンスクラス】
#   - db.t3.micro:  2 vCPU, 1 GB RAM  （無料枠対象）
#   - db.t3.small:  2 vCPU, 2 GB RAM
#   - db.t3.medium: 2 vCPU, 4 GB RAM
#   - db.r5.large:  2 vCPU, 16 GB RAM （メモリ最適化、本番向け）
#
# ※ EC2と異なり「db.」プレフィックスが付きます
variable "db_instance_class" {
  description = "RDSインスタンスクラス"
  type        = string
  default     = "db.t3.micro"  # 無料枠対象（12ヶ月間、月750時間まで）
}

# データベース名
# RDS作成時に自動作成されるデータベースの名前
# アプリケーションからはこの名前で接続します
variable "db_name" {
  description = "データベース名"
  type        = string
  default     = "terra_test_sato"
}

# データベースマスターユーザー名
# RDSの管理者ユーザー名
# 本番環境では "admin" 以外の推測しにくい名前を推奨
variable "db_username" {
  description = "データベースマスターユーザー名"
  type        = string
  default     = "admin"
}

# データベースマスターパスワード
# RDSの管理者パスワード
#
# 【重要】
#   - default値を設定していないため、実行時に必ず指定が必要
#   - sensitive = true により、terraform plan/apply の出力でマスクされる
#   - terraform.tfvars ファイルで設定するか、環境変数 TF_VAR_db_password で指定
#
# 【パスワード要件（MySQL）】
#   - 8文字以上
#   - 英大文字、英小文字、数字を含む
#   - 特殊文字も推奨（ただし @, ", / は使用不可）
variable "db_password" {
  description = "データベースマスターパスワード"
  type        = string
  sensitive   = true  # 出力時にマスク表示（セキュリティ対策）
  # default は意図的に設定しない（実行時に必ず指定させる）
}