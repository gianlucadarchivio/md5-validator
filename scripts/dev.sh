#!/usr/bin/env bash
# Dev mode: uvicorn con --reload, monta el código del host.
# Requiere docker compose y el archivo compose.dev.yml.
set -euo pipefail

cd "$(dirname "$0")/.."

echo "[dev] starting in watch mode (Ctrl+C para salir)"
docker compose -f docker-compose.yml -f docker-compose.dev.yml up --build
