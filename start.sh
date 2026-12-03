#!/bin/zsh
set -e

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKEND_DIR="$ROOT_DIR/backend"

echo "[Aegis] Checking port 4000..."
EXISTING_PIDS=$(lsof -ti :4000 2>/dev/null || true)
if [ -n "$EXISTING_PIDS" ]; then
  echo "[Aegis] Stopping existing process(es) on port 4000: $EXISTING_PIDS"
  kill $EXISTING_PIDS 2>/dev/null || true
  sleep 1
fi

echo "[Aegis] Starting Node.js backend + Web UI on http://localhost:4000 ..."
cd "$BACKEND_DIR"
exec npm run dev
