#!/usr/bin/env bash
# shellcheck shell=bash

CONTAINER_NAME="${CONTAINER_NAME:-openbao}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "${ROOT_DIR}" || {
  echo "[ERROR] Could not change directory to '${ROOT_DIR}'." >&2
  exit 1
}

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

## -T when no TTY (cron/CI), interactive otherwise
if [[ -t 0 && -t 1 ]]; then
  DX=(docker compose exec)
else
  # shellcheck disable=SC2034
  DX=(docker compose exec -T)
fi

check_container() {
  if ! docker compose ps --services --status running | grep -qx "$CONTAINER_NAME"; then
    echo "[ERROR] container '$CONTAINER_NAME' is not running" >&2
    exit 1
  fi
}
