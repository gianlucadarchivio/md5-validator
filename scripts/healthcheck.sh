#!/usr/bin/env bash
# Polls /health every 5 seconds.
#   - exit 1 si falla más de FAIL_THRESHOLD veces seguidas
#   - exit 0 si recibe SIGINT/SIGTERM
set -euo pipefail

PORT="${NGINX_PORT:-8080}"
URL="${HEALTH_URL:-http://localhost:${PORT}/health}"
INTERVAL="${HEALTH_INTERVAL:-5}"
FAIL_THRESHOLD="${HEALTH_FAIL_THRESHOLD:-3}"

trap 'echo; echo "[health] stopped"; exit 0' INT TERM

fails=0
echo "[health] polling ${URL} every ${INTERVAL}s (threshold=${FAIL_THRESHOLD})"

while true; do
  ts="$(date +'%Y-%m-%dT%H:%M:%S%z')"
  if code=$(curl -fsS -o /dev/null -w '%{http_code}' --max-time 3 "$URL"); then
    fails=0
    echo "[$ts] OK  ($code)"
  else
    fails=$((fails + 1))
    echo "[$ts] FAIL (consecutive=$fails)"
    if (( fails >= FAIL_THRESHOLD )); then
      echo "[health] umbral de fallas alcanzado ($fails)" >&2
      exit 1
    fi
  fi
  sleep "$INTERVAL"
done
