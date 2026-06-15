#!/usr/bin/env bash
# Builds the API docker image via docker compose.
set -euo pipefail

cd "$(dirname "$0")/.."

TAG="${IMAGE_TAG:-local}"
export IMAGE_TAG="$TAG"

echo "[build] building image md5-api:${TAG}"
docker compose build --pull

echo "[build] done"
docker images | grep md5-api || true
