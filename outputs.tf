# =============================================================================
# 出力値（Outputs）
# =============================================================================
# このファイルでは、terraform apply完了後に表示される情報を定義します。
#
# 【outputとは】
#   - terraform apply完了時にコンソールに表示される値
#   - 他のTerraformモジュールから参照可能
#   - terraform output コマンドで後から確認可能
#
# 【outputブロックの構成要素】
#   - description: 出力値の説明
#   - value: 出力する値（リソースの属性を参照）
#   - sensitive: true にすると出力時にマスク表示
#
# 【よく使うコマンド】
#   terraform output              # 全ての出力値を表示
#   terraform output ec2_public_ip  # 特定の出力値を表示
#   terraform output -raw private_key_pem > key.pem  # 生の値をファイルに保存
# =============================================================================

# =============================================================================
# VPC関連の出力
# =============================================================================

# VPC ID
# 他のリソースからVPCを参照する際に使用
output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

# =============================================================================
# サブネット関連の出力
# =============================================================================

# パブリックサブネットID
output "public_subnet_id" {
  description = "パブリックサブネット ID"
  value       = aws_subnet.public.id
}

# プライベートサブネットID（複数）
# [*] で全要素のIDをリストとして取得
output "private_subnet_ids" {
  description = "プライベートサブネット ID"
  value       = aws_subnet.private[*].id
}

# =============================================================================
# EC2関連の出力
# =============================================================================

# EC2インスタンスID
output "ec2_instance_id" {
  description = "EC2インスタンス ID"
  value       = aws_instance.web_ap.id
}

# EC2パブリックIP
# ブラウザからのアクセスやSSH接続に使用
# ※ インスタンス停止・起動で変わる可能性あり（Elastic IPで固定可能）
output "ec2_public_ip" {
  description = "EC2パブリックIP（Webアクセス用）"
  value       = aws_instance.web_ap.public_ip
}

# EC2パブリックDNS
# AWSが自動付与するDNS名
# 例: ec2-XX-XX-XX-XX.ap-northeast-1.compute.amazonaws.com
output "ec2_public_dns" {
  description = "EC2パブリックDNS"
  value       = aws_instance.web_ap.public_dns
}

# =============================================================================
# RDS関連の出力
# =============================================================================

# RDSエンドポイント（ホスト:ポート形式）
# アプリケーションからの接続に使用
# 例: webapp-mysql.xxxxxxxxxxxx.ap-northeast-1.rds.amazonaws.com:3306
output "rds_endpoint" {
  description = "RDSエンドポイント"
  value       = aws_db_instance.mysql.endpoint
}

# RDSホスト名（ポートなし）
# DB接続文字列でホスト名のみ必要な場合に使用
output "rds_address" {
  description = "RDSホスト名（ポートなし）"
  value       = aws_db_instance.mysql.address
}

# RDSポート
# MySQLのデフォルトポート: 3306
output "rds_port" {
  description = "RDSポート"
  value       = aws_db_instance.mysql.port
}

# データベース名
output "rds_database_name" {
  description = "データベース名"
  value       = aws_db_instance.mysql.db_name
}

# =============================================================================
# SSH秘密鍵の出力
# =============================================================================
# EC2にSSH接続するための秘密鍵
#
# 【取得方法】
#   terraform output -raw private_key_pem > webapp-keypair.pem
#   chmod 400 webapp-keypair.pem
#
# 【注意】
#   - sensitive = true により、通常のterraform outputでは表示されない
#   - -raw オプションで生の値を取得可能
#   - 秘密鍵は安全に保管し、他人に共有しないこと
# =============================================================================

output "private_key_pem" {
  description = "SSH接続用の秘密鍵（保存してください）"
  value       = tls_private_key.ec2.private_key_pem
  sensitive   = true  # コンソール出力時にマスク表示
}

# =============================================================================
# 接続情報サマリ
# =============================================================================
# terraform apply完了時に、次のステップをガイドする情報を表示
# ヒアドキュメント（<<-EOF）を使用して複数行の文字列を定義
# =============================================================================

output "connection_info" {
  description = "接続情報サマリ"
  value = <<-EOF

  ============================================
  接続情報
  ============================================

  【Webアクセス】
  URL: http://${aws_instance.web_ap.public_ip}

  【SSH接続】
  ssh -i webapp-keypair.pem ec2-user@${aws_instance.web_ap.public_ip}

  【RDS接続情報】
  Host: ${aws_db_instance.mysql.address}
  Port: ${aws_db_instance.mysql.port}
  Database: ${aws_db_instance.mysql.db_name}
  Username: ${var.db_username}

  【次のステップ】
  1. 秘密鍵を保存:
     terraform output -raw private_key_pem > webapp-keypair.pem
     chmod 400 webapp-keypair.pem

  2. EC2にSSH接続して、GunicornサービスにDB接続情報を設定:
     sudo vi /etc/systemd/system/webapp.service
     # Environment行のコメントを外してRDS情報を設定
     sudo systemctl daemon-reload
     sudo systemctl restart webapp

  EOF
}
