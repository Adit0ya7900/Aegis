#!/usr/bin/env bash
# One-command deploy to AWS Lightsail from your own machine.
#   1) cp deploy/deploy.env.example deploy/deploy.env   and fill it in
#   2) bash deploy/deploy.sh
# First run installs everything; later runs just sync code and restart.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONF="${1:-$ROOT/deploy/deploy.env}"
[ -f "$CONF" ] || { echo "Missing $CONF - copy deploy/deploy.env.example to deploy/deploy.env and fill it in."; exit 1; }
# shellcheck disable=SC1090
source "$CONF"

for v in SSH_HOST SSH_USER SSH_KEY JWT_SECRET DATABASE_URL; do
  [ -n "${!v:-}" ] || { echo "Missing required value: $v in $CONF"; exit 1; }
done
SSH_KEY="${SSH_KEY/#\~/$HOME}"
SSH_PORT="${SSH_PORT:-22}"
[ -f "$SSH_KEY" ] || { echo "SSH key not found: $SSH_KEY"; exit 1; }
[ ${#JWT_SECRET} -ge 32 ] || { echo "JWT_SECRET must be at least 32 characters."; exit 1; }

SSH_OPTS=(-i "$SSH_KEY" -p "$SSH_PORT" -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30)
ssh_run() { ssh "${SSH_OPTS[@]}" "$SSH_USER@$SSH_HOST" "$@"; }

# ---- Address ----
if [ -n "${DOMAIN:-}" ]; then
  HOST="$DOMAIN"
  RESOLVED="$(getent hosts "$DOMAIN" | awk '{print $1; exit}' || true)"
  if [ "$RESOLVED" != "$SSH_HOST" ]; then
    echo "WARNING: $DOMAIN resolves to '${RESOLVED:-nothing}', not $SSH_HOST."
    echo "         HTTPS certificate issuance will fail until the DNS A record points at $SSH_HOST."
    read -r -p "Continue anyway? [y/N] " ans; [ "$ans" = "y" ] || exit 1
  fi
else
  HOST="${SSH_HOST//./-}.sslip.io"
fi
echo "[deploy] Target: $SSH_USER@$SSH_HOST  ->  https://$HOST"

echo "[deploy] Testing SSH..."
ssh_run 'echo connected' >/dev/null
ssh_run 'command -v rsync >/dev/null || sudo apt-get install -y rsync >/dev/null'

# ---- Flutter web build (optional) ----
if command -v flutter >/dev/null 2>&1; then
  echo "[deploy] Building Flutter web..."
  (cd "$ROOT/frontend" && flutter build web --release)
elif [ -f "$ROOT/frontend/build/web/index.html" ]; then
  echo "[deploy] Flutter not installed; using existing frontend/build/web."
else
  echo "[deploy] Flutter not installed and no build found: the server will serve the simple built-in web page."
fi

# ---- Sync code ----
echo "[deploy] Uploading code..."
RSYNC_SSH="ssh ${SSH_OPTS[*]}"
ssh_run 'mkdir -p ~/Aegis/frontend/build'
rsync -az --delete -e "$RSYNC_SSH" \
  --exclude node_modules --exclude .env --exclude uploads --exclude 'deploy/deploy.env' \
  "$ROOT/backend" "$ROOT/deploy" "$SSH_USER@$SSH_HOST:~/Aegis/"
if [ -f "$ROOT/frontend/build/web/index.html" ]; then
  rsync -az --delete -e "$RSYNC_SSH" "$ROOT/frontend/build/web" "$SSH_USER@$SSH_HOST:~/Aegis/frontend/build/"
fi

# ---- Write backend/.env (never printed, never committed) ----
q() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }
TMP_ENV="$(mktemp)"; trap 'rm -f "$TMP_ENV"' EXIT; chmod 600 "$TMP_ENV"
{
  echo "NODE_ENV=production"
  echo "PORT=4000"
  echo "CORS_ORIGIN=https://$HOST"
  echo "JWT_SECRET=$(q "$JWT_SECRET")"
  echo "DATABASE_URL=$(q "$DATABASE_URL")"
  echo "PGSSL=true"
  echo "DEFAULT_HELP_RADIUS_KM=5"
  echo "MAX_UPLOAD_SIZE_MB=50"
  echo "GEMINI_API_KEY=$(q "${GEMINI_API_KEY:-}")"
  echo "GEMINI_MODEL=$(q "${GEMINI_MODEL:-gemini-3.5-flash-lite}")"
  echo "SMTP_SERVICE=$(q "${SMTP_SERVICE:-}")"
  echo "SMTP_USER=$(q "${SMTP_USER:-}")"
  echo "SMTP_PASS=$(q "${SMTP_PASS:-}")"
  echo "SMTP_FROM=$(q "${SMTP_FROM:-}")"
  echo "SEED_DEFAULT_ADMIN=${SEED_DEFAULT_ADMIN:-false}"
} > "$TMP_ENV"
scp -i "$SSH_KEY" -P "$SSH_PORT" -o StrictHostKeyChecking=accept-new -q "$TMP_ENV" "$SSH_USER@$SSH_HOST:~/Aegis/backend/.env"
ssh_run 'chmod 600 ~/Aegis/backend/.env'

# ---- Install / update on the server ----
echo "[deploy] Configuring server..."
if ssh_run 'systemctl is-enabled aegis >/dev/null 2>&1'; then
  ssh_run 'cd ~/Aegis/backend && npm ci --omit=dev --no-audit --no-fund'
else
  ssh_run "AEGIS_HOST='$HOST' bash ~/Aegis/deploy/setup-lightsail.sh"
fi
ssh_run "echo 'AEGIS_HOST=$HOST' | sudo tee /etc/caddy/aegis.env >/dev/null"

if [ "${RUN_MIGRATIONS:-true}" = "true" ]; then
  echo "[deploy] Applying database schema..."
  ssh_run 'cd ~/Aegis/backend && npm run db:migrate'
fi

echo "[deploy] Restarting services..."
ssh_run 'sudo systemctl restart aegis caddy && sudo systemctl enable --now aegis-health.timer >/dev/null'

echo "[deploy] Waiting for health check..."
for i in $(seq 1 20); do
  if ssh_run 'curl -fsS http://127.0.0.1:4000/health' >/dev/null 2>&1; then
    echo "[deploy] Backend is healthy."
    echo "[deploy] Open: https://$HOST   (certificate may take ~30s on first run)"
    exit 0
  fi
  sleep 3
done
echo "[deploy] Backend did not become healthy. Logs: ssh ... 'journalctl -u aegis -n 50 --no-pager'"
exit 1
