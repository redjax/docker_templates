#!/usr/bin/env bash
set -euo pipefail

if ! command -v docker >/dev/null 2>&1; then
  echo "[ERROR] Docker is not installed" >&2
  exit 1
fi

# renovate: datasource=docker depName=renovate/renovate
RENOVATE_VERSION="${RENOVATE_VERSION:-43.244.3}"
RENOVATE_CONFIG="renovate.json"

if [[ -n "${1:-}" ]]; then
  RENOVATE_CONFIG="${1}"
fi

docker run --rm -v "$PWD:/repo" -w /repo renovate/renovate:latest \
  renovate-config-validator --strict "${RENOVATE_CONFIG}"
