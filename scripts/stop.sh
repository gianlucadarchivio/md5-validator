#!/usr/bin/env bash
# Stops the stack. Use --clean to also remove volumes and orphans.
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ "${1:-}" == "--clean" ]]; then
  echo "[stop] tearing down (volumes + orphans)"
  docker compose down -v --remove-orphans
else
  echo "[stop] stopping containers"
  docker compose down
fi

echo "[stop] done"
