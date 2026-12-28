#!/usr/bin/env bash
set -euo pipefail

##############################################################################################
# Usage: install-policies.sh [-f] [-p file.hcl ...]                                          #
#                                                                                            #
# Policy name = file basename without .hcl. Needs BAO_TOKEN with policy-write rights in env. #
##############################################################################################

source "$(dirname "$0")/_lib.sh"
check_container

POLICY_DIR="${POLICY_DIR:-./config/policies}"
FORCE=0
FILES=()

usage() {
  cat <<EOF
Usage:
  ${0##/*} -f [POLICY_FILE]

Options:
  -f, --force                             Install without prompting.
  -p, --policy [path/to/policy-file.hcl]  Create policy from file.
  -h, --help                              Print this help menu.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
  -f | --force)
    FORCE=1
    shift
    ;;
  -p | --policy)
    [[ -n "${2:-}" ]] || {
      echo "[ERROR] --policy needs a path" >&2

      usage
      exit 1
    }

    FILES+=("$2")
    shift 2
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    echo "[ERROR] Unknown argument: $1" >&2

    usage
    exit 1
    ;;
  esac
done

if [[ ${#FILES[@]} -eq 0 ]]; then
  while IFS= read -r -d '' f; do FILES+=("$f"); done \
    < <(find "$POLICY_DIR" -type f -name '*.hcl' ! -name '*example*.hcl' -print0)
fi

[[ ${#FILES[@]} -gt 0 ]] || {
  echo "[INFO] No policy files found"
  exit 0
}

for f in "${FILES[@]}"; do
  [[ -f "$f" ]] || {
    echo "[WARN] $f missing, skipping"
    continue
  }

  name="$(basename "$f" .hcl)"

  if [[ $FORCE -ne 1 ]]; then
    read -r -n 1 -p "Install policy '$name' from '$f'? [y/N] " yn

    echo

    [[ "$yn" =~ ^[Yy]$ ]] || {
      echo "Skipping $name"
      continue
    }
  fi

  ## Pipe via stdin so nested dirs (apps/) work without path mapping
  if docker compose exec -T -e BAO_TOKEN "$CONTAINER_NAME" bao policy write "$name" - <"$f"; then
    echo "Installed: $name"
  else
    echo "[WARN] Failed: $name" >&2
  fi
done
