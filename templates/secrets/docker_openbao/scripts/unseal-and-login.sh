#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/_lib.sh"

check_container

status_json() {
  "${DX[@]}" "$CONTAINER_NAME" bao status -format=json 2>/dev/null || true
}

st="$(status_json)"

[[ -n "$st" ]] || {
  echo "[ERROR] could not read status" >&2
  exit 1
}

[[ "$(jq -r .initialized <<<"$st")" == "true" ]] || {
  echo "[ERROR] not initialized; run scripts/init.sh" >&2
  exit 1
}

if [[ "$(jq -r .sealed <<<"$st")" == "true" ]]; then
  threshold="$(jq -r .t <<<"$st")"

  echo "Sealed. Need $threshold key(s); paste one per prompt."

  for ((i = 1; i <= threshold; i++)); do
    echo "Unseal key #$i"
    "${DX[@]}" "$CONTAINER_NAME" bao operator unseal >/dev/null
  done
else
  echo "Already unsealed."
fi

if [[ "${1:-}" == "--login" ]]; then
  "${DX[@]}" "$CONTAINER_NAME" bao login
fi

echo "OpenBao is ready."
