# =============================================================================
# EC2インスタンス設定
# =============================================================================
# このファイルでは、Webサーバー（EC2インスタンス）を構築します。
#
# 【構成】
#   EC2 (Amazon Linux 2023)
#   ├── Apache (httpd) - Webサーバー/リバースプロキシ
#   ├── Gunicorn - WSGIサーバー（APサーバー）
#   └── Flask - Webアプリケーションフレームワーク
#
# 【通信フロー】
#   ブラウザ → Apache:80 → Gunicorn:8000 → Flask → RDS:3306
#
# 【リソースの依存関係】
#   tls_private_key → aws_key_pair → aws_instance
#   aws_ami（データソース）→ aws_instance
# =============================================================================

# =============================================================================
# キーペア（SSH用）
# =============================================================================
# EC2インスタンスにSSH接続するための認証キーペアを作成
# Terraformで秘密鍵を生成し、公開鍵をAWSに登録します
# =============================================================================

# -----------------------------------------------------------------------------
# TLSプロバイダーで秘密鍵を生成
# -----------------------------------------------------------------------------
# tls_private_keyリソースは、ローカルで秘密鍵/公開鍵のペアを生成
# 生成された秘密鍵はTerraformのstateに保存される（取り扱い注意）
# -----------------------------------------------------------------------------
resource "tls_private_key" "ec2" {
  algorithm = "RSA"    # 暗号化アルゴリズム（RSA or ECDSA）
  rsa_bits  = 4096     # RSA鍵のビット長（2048/4096、大きいほど安全）
}

# -----------------------------------------------------------------------------
# AWSキーペアを作成
# -----------------------------------------------------------------------------
# 生成した公開鍵をAWSに登録し、EC2インスタンスで使用できるようにする
# -----------------------------------------------------------------------------
resource "aws_key_pair" "ec2" {
  key_name = "${var.project_name}-keypair"

  # tls_private_keyで生成した公開鍵（OpenSSH形式）
  public_key = tls_private_key.ec2.public_key_openssh

  tags = {
    Name = "${var.project_name}-keypair"
  }
}

# =============================================================================
# AMI（Amazon Machine Image）
# =============================================================================
# EC2インスタンスの起動に使用するOSイメージ
# 権限の関係でAMI IDを直接指定
# =============================================================================

locals {
  # Amazon Linux 2023 AMI ID（直接指定）
  ami_id = "ami-0da7e6494d4770776"
}

# =============================================================================
# EC2インスタンス
# =============================================================================
# Web/APサーバーとして機能するEC2インスタンスを作成
# user_dataスクリプトで、起動時に自動的にソフトウェアをインストール
# =============================================================================

resource "aws_instance" "web_ap" {
  # 使用するAMI（Amazon Linux 2023）
  ami = local.ami_id

  # インスタンスタイプ（CPUとメモリのスペック）
  instance_type = var.ec2_instance_type  # t3.small

  # SSH接続用のキーペア
  key_name = aws_key_pair.ec2.key_name

  # 配置するサブネット（パブリックサブネット）
  subnet_id = aws_subnet.public.id

  # 適用するセキュリティグループ
  vpc_security_group_ids = [aws_security_group.ec2.id]

  # ルートボリューム（OSがインストールされるディスク）の設定
  root_block_device {
    volume_size           = 8       # ディスクサイズ（GB）
    volume_type           = "gp3"   # ボリュームタイプ（gp3 = 汎用SSD、最新世代）
    delete_on_termination = true    # インスタンス削除時にボリュームも削除
  }

  # ---------------------------------------------------------------------------
  # ユーザーデータ（user_data）
  # ---------------------------------------------------------------------------
  # EC2インスタンス初回起動時に自動実行されるスクリプト
  # Apache, Python, Gunicorn, Flaskをインストールし、Webアプリを構築
  #
  # 【ヒアドキュメント記法】
  #   <<-EOF 〜 EOF: 複数行の文字列を記述
  #   "-" をつけると、先頭のインデントを無視
  # ---------------------------------------------------------------------------
  user_data = <<-EOF
              #!/bin/bash
              set -e

              # システムアップデート
              dnf update -y

              # Apache（httpd）インストール
              dnf install -y httpd

              # Apacheを起動・自動起動設定
              systemctl start httpd
              systemctl enable httpd

              # Python3とpipインストール
              dnf install -y python3 python3-pip python3-devel

              # MySQLクライアントとPython用MySQLコネクタをインストール
              dnf install -y mariadb105
              pip3 install pymysql

              # Flask と Gunicorn インストール
              pip3 install flask gunicorn

              # アプリケーションディレクトリ作成
              mkdir -p /var/www/webapp
              mkdir -p /var/www/webapp/templates

              # Flaskアプリケーションファイル作成
              cat > /var/www/webapp/app.py << 'APPEOF'
              from flask import Flask, render_template
              import pymysql
              import os

              app = Flask(__name__)

              # DB接続情報（環境変数から取得）
              DB_HOST = os.environ.get('DB_HOST', 'localhost')
              DB_USER = os.environ.get('DB_USER', 'admin')
              DB_PASSWORD = os.environ.get('DB_PASSWORD', '')
              DB_NAME = os.environ.get('DB_NAME', 'appdb')

              @app.route('/')
              def index():
                  return render_template('index.html')

              @app.route('/db')
              def db_test():
                  try:
                      connection = pymysql.connect(
                          host=DB_HOST,
                          user=DB_USER,
                          password=DB_PASSWORD,
                          database=DB_NAME,
                          cursorclass=pymysql.cursors.DictCursor
                      )
                      with connection:
                          with connection.cursor() as cursor:
                              cursor.execute("SELECT VERSION() as version")
                              result = cursor.fetchone()
                              return f"<h1>DB Connection Success!</h1><p>MySQL Version: {result['version']}</p>"
                  except Exception as e:
                      return f"<h1>DB Connection Failed</h1><p>Error: {str(e)}</p>"

              if __name__ == '__main__':
                  app.run(host='0.0.0.0', port=8000)
              APPEOF

              # HTMLテンプレート作成
              cat > /var/www/webapp/templates/index.html << 'HTMLEOF'
              <!DOCTYPE html>
              <html lang="ja">
              <head>
                  <meta charset="UTF-8">
                  <meta name="viewport" content="width=device-width, initial-scale=1.0">
                  <title>Web Application</title>
                  <style>
                      body { font-family: Arial, sans-serif; margin: 40px; }
                      h1 { color: #333; }
                      a { color: #0066cc; }
                  </style>
              </head>
              <body>
                  <h1>Welcome to Web Application</h1>
                  <p>Apache + Gunicorn + Flask で動作しています。</p>
                  <p><a href="/db">DB接続テスト</a></p>
              </body>
              </html>
              HTMLEOF

              # Gunicorn用のsystemdサービスファイル作成
              cat > /etc/systemd/system/webapp.service << 'SERVICEEOF'
              [Unit]
              Description=Gunicorn instance to serve webapp
              After=network.target

              [Service]
              User=root
              Group=root
              WorkingDirectory=/var/www/webapp
              Environment="PATH=/usr/local/bin:/usr/bin"
              # 以下の環境変数はRDS作成後に設定してください
              # Environment="DB_HOST=your-rds-endpoint"
              # Environment="DB_USER=admin"
              # Environment="DB_PASSWORD=your-password"
              # Environment="DB_NAME=appdb"
              ExecStart=/usr/local/bin/gunicorn --workers 3 --bind 127.0.0.1:8000 app:app

              [Install]
              WantedBy=multi-user.target
              SERVICEEOF

              # systemdをリロードしてGunicornを起動
              systemctl daemon-reload
              systemctl start webapp
              systemctl enable webapp

              # Apacheのリバースプロキシ設定
              cat > /etc/httpd/conf.d/webapp.conf << 'APACHEEOF'
              <VirtualHost *:80>
                  ServerName localhost

                  # リバースプロキシ設定（80ポートを8000ポートへ転送）
                  ProxyPreserveHost On
                  ProxyPass / http://127.0.0.1:8000/
                  ProxyPassReverse / http://127.0.0.1:8000/
              </VirtualHost>
              APACHEEOF

              # Apacheを再起動してリバースプロキシを有効化
              systemctl restart httpd
              EOF
  # ---------------------------------------------------------------------------
  # user_dataスクリプトの処理概要:
  # ---------------------------------------------------------------------------
  # 1. dnf update: システムパッケージを最新化
  # 2. Apache (httpd) インストール・起動
  # 3. Python3, pip, 開発ツールのインストール
  # 4. MySQLクライアント (mariadb105) インストール
  # 5. Flask, Gunicorn, PyMySQL をpipでインストール
  # 6. Flaskアプリケーション (app.py) を作成
  # 7. HTMLテンプレート (index.html) を作成
  # 8. Gunicornのsystemdサービスファイルを作成
  # 9. Apacheのリバースプロキシ設定 (webapp.conf) を作成
  # 10. 各サービスを起動・有効化
  #
  # 【注意】
  #   - user_dataは初回起動時のみ実行される
  #   - 実行ログは /var/log/cloud-init-output.log で確認可能
  #   - RDSの接続情報は、構築後に手動で設定が必要
  # ---------------------------------------------------------------------------

  tags = {
    Name = "${var.project_name}-web-ap-server"
  }
}
