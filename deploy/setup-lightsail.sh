#!/usr/bin/env bash
# One-time setup on a fresh Ubuntu 22.04/24.04 Lightsail instance (run as the "ubuntu" user).
# Usage: bash deploy/setup-lightsail.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PUBLIC_IP="$(curl -s https://checkip.amazonaws.com | tr -d '[:space:]')"
AEGIS_HOST="${AEGIS_HOST:-${PUBLIC_IP//./-}.sslip.io}"

echo "[aegis] Installing Node.js 22 and Caddy..."
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
sudo apt-get install -y nodejs debian-keyring debian-archive-keyring apt-transport-https curl
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list >/dev/null
sudo apt-get update && sudo apt-get install -y caddy

echo "[aegis] Installing backend dependencies..."
cd "$REPO_DIR/backend"
npm ci --omit=dev
# Low-memory instances (1 GB): add 1 GB swap once so npm/node never get OOM-killed
if ! swapon --show | grep -q .; then
  sudo fallocate -l 1G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi
[ -f .env ] || { cp .env.example .env; echo "[aegis] Created backend/.env - EDIT IT (JWT_SECRET, DATABASE_URL, CORS_ORIGIN) before starting."; }

echo "[aegis] Configuring Caddy for https://$AEGIS_HOST ..."
sudo cp "$REPO_DIR/deploy/Caddyfile" /etc/caddy/Caddyfile
echo "AEGIS_HOST=$AEGIS_HOST" | sudo tee /etc/caddy/aegis.env >/dev/null
sudo mkdir -p /etc/systemd/system/caddy.service.d
printf '[Service]\nEnvironmentFile=/etc/caddy/aegis.env\n' | sudo tee /etc/systemd/system/caddy.service.d/env.conf >/dev/null

echo "[aegis] Installing systemd service..."
sed "s#/home/ubuntu/Aegis#${REPO_DIR}#g; s#User=ubuntu#User=$(whoami)#" "$REPO_DIR/deploy/aegis.service" | sudo tee /etc/systemd/system/aegis.service >/dev/null
sudo cp "$REPO_DIR/deploy/aegis-health.service" "$REPO_DIR/deploy/aegis-health.timer" /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable aegis caddy aegis-health.timer

echo "[aegis] Done. Next: edit backend/.env, upload frontend/build/web, then:"
echo "        sudo systemctl restart aegis caddy aegis-health.timer"
echo "        Site will be at https://$AEGIS_HOST"
