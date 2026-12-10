#!/bin/bash
# Cài server giọng đọc Bé Vui Học lên một máy Ubuntu mới (ví dụ máy ảo Always Free của Oracle Cloud).
# Dùng làm "Cloud-init script" khi tạo máy, hoặc chạy tay:  curl -fsSL <link tới file này> | sudo bash
set -euxo pipefail
exec > >(tee -a /var/log/be-vui-hoc-voice.log) 2>&1

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl git iptables-persistent
command -v docker >/dev/null || curl -fsSL https://get.docker.com | sh

# Ảnh Ubuntu của Oracle chặn mọi cổng trừ 22: mở 80 và 443 cho HTTPS
for p in 80 443; do
  iptables -C INPUT -p tcp --dport $p -j ACCEPT 2>/dev/null || iptables -I INPUT 5 -p tcp --dport $p -j ACCEPT
done
netfilter-persistent save || true

BRANCH="${BRANCH:-main}"
if [ -d /opt/be-vui-hoc ]; then git -C /opt/be-vui-hoc pull; else git clone -b "$BRANCH" https://github.com/nghia-luong/be-vui-hoc /opt/be-vui-hoc; fi
cd /opt/be-vui-hoc/tts/server/deploy

IP=$(curl -fsS https://api.ipify.org)
echo "DOMAIN=${IP//./-}.sslip.io" > .env
docker compose up -d --build

echo "https://${IP//./-}.sslip.io" > /root/voice-url.txt
echo "XONG. Địa chỉ server giọng đọc: https://${IP//./-}.sslip.io"
