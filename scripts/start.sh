#!/usr/bin/env bash
# Starts the stack in detached mode and waits until /health responds 200.
set -euo pipefail

cd "$(dirname "$0")/.."

PORT="${NGINX_PORT:-8080}"
TIMEOUT="${START_TIMEOUT:-60}"

export NGINX_PORT="$PORT"

echo "[start] bringing stack up on port ${PORT}"
docker compose up -d

echo "[start] waiting for /health (timeout=${TIMEOUT}s)"
deadline=$(( $(date +%s) + TIMEOUT ))
until curl -fsS "http://localhost:${PORT}/health" >/dev/null 2>&1; do
  if (( $(date +%s) > deadline )); then
    echo "[start] timeout waiting for /health" >&2
    docker compose ps
    docker compose logs --tail=50
    exit 1
  fi
  sleep 2
done

echo "[start] up and healthy → http://localhost:${PORT}"
echo "[start] swagger      → http://localhost:${PORT}/docs"
