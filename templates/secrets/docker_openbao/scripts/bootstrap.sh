#!/usr/bin/env bash
set -euo pipefail

##############################################################################################
# Bootstrap a freshly initialized & unsealed OpenBao                                         #
#                                                                                            #
# Run this script after bringin the Openbao stack up with docker compose up -d.              #
#                                                                                            #
# Usage: BAO_TOKEN=<admin/root token> ./scripts/bootstrap.sh [--backup]                      #
#                                                                                            #
# Does: KV v2 at secret/ -> install policies -> snapshot-agent AppRole -> age backup setup   #
# Safe to re-run. Does NOT revoke the root token or touch audit config (use the config file).#
##############################################################################################

cd "$(dirname "$0")/.."

source ./scripts/_lib.sh
check_container

: "${BAO_TOKEN:?export BAO_TOKEN with an admin token first}"

RUN_BACKUP=0
case "${1:-}" in
--backup) RUN_BACKUP=1 ;;
-h | --help)
  sed -n '4,9p' "$0"
  exit 0
  ;;
"") ;;
*)
  echo "[ERROR] Unknown argument: $1" >&2
  exit 1
  ;;
esac

bx() {
  docker compose exec -T -e BAO_TOKEN "$CONTAINER_NAME" bao "$@"
}

## 0. Must be initialized and unsealed (bao status: exit 0 = unsealed, 2 = sealed)
rc=0
bx status >/dev/null 2>&1 || rc=$?
[[ $rc -eq 0 ]] || {
  echo "[ERROR] OpenBao is not unsealed (bao status exit code $rc)" >&2
  exit 1
}

## 1. KV v2 at secret/
if bx secrets list -format=json | jq -e '."secret/"' >/dev/null; then
  echo "[SKIP] secret/ already enabled"
else
  bx secrets enable -path=secret kv-v2
  echo "[OK] Enabled KV v2 at secret/"
fi

## 2. Policies (skips *example* files)
./scripts/install-policies.sh -f

## 3. Backup encryption key + recipients file
if [[ -f backup-recipients.txt && -f .backup/age.key ]]; then
  echo "[SKIP] age key and recipients already exist"
else
  ./scripts/backup-init.sh
fi

## 4. Snapshot AppRole (approle-create.sh issues a new secret_id, so only run it once)
if [[ -f .approle/snapshot-agent/role_id && -f .approle/snapshot-agent/secret_id ]]; then
  echo "[SKIP] .approle/snapshot-agent already exists"
else
  ./scripts/approle-create.sh snapshot-agent
fi

## 5. Optional first backup
if [[ $RUN_BACKUP -eq 1 ]]; then
  ./scripts/backup.sh
fi

echo "[DONE] Bootstrap complete. Next: store a secret, create an admin token, then consider revoking the root token."
