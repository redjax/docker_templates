#!/usr/bin/env bash
set -euo pipefail

##############################################################################################
# Backup Openbao                                                                             #
#                                                                                            #
# Nightly: raft snapshot -> age-encrypt -> copy to rclone remotes -> prune.                  #
# The snapshot is streamed out of the container straight into age (no plaintext on host).    #
#                                                                                            #
# Cron: 15 3 * * *  cd /path/to/docker_openbao && ./scripts/backup.sh >>logs/backup.log 2>&1 #
##############################################################################################

cd "$(dirname "$0")/.."

source ./scripts/_lib.sh
check_container

CRED_DIR="${BACKUP_CRED_DIR:-./.approle/snapshot-agent}"
RECIPIENTS="${BACKUP_AGE_RECIPIENTS:-./backup-recipients.txt}"
KEEP="${BACKUP_KEEP:-30}"
BACKUP_DIR="${OPENBAO_BACKUP_DIR:-./backups}"

command -v age >/dev/null || {
  echo "[ERROR] age not installed" >&2
  exit 1
}

[[ -f "$RECIPIENTS" ]] || {
  echo "[ERROR] recipients file $RECIPIENTS missing (run scripts/backup-init.sh)" >&2
  exit 1
}

[[ -f "$CRED_DIR/role_id" && -f "$CRED_DIR/secret_id" ]] || {
  echo "[ERROR] AppRole credentials missing in $CRED_DIR" >&2
  exit 1
}

umask 077
mkdir -p "$BACKUP_DIR"

ts="$(date -u +%Y%m%dT%H%M%SZ)"
snap="openbao-$ts.snap"
out="$BACKUP_DIR/$snap.age"
tmp="$out.tmp"

BAO_ROLE_ID="$(<"$CRED_DIR/role_id")"
BAO_SECRET_ID="$(<"$CRED_DIR/secret_id")"
export BAO_ROLE_ID BAO_SECRET_ID

if ! docker compose exec -T -e BAO_ROLE_ID -e BAO_SECRET_ID "$CONTAINER_NAME" sh -c '
  set -e
  f="/tmp/'"$snap"'"
  trap "rm -f \"$f\"" EXIT
  tok="$(bao write -field=token auth/approle/login role_id="$BAO_ROLE_ID" secret_id="$BAO_SECRET_ID")"
  BAO_TOKEN="$tok" bao operator raft snapshot save "$f" >&2
  cat "$f"
' | age -R "$RECIPIENTS" -o "$tmp"; then
  rm -f "$tmp"
  unset BAO_ROLE_ID BAO_SECRET_ID
  echo "[ERROR] snapshot or encryption failed" >&2
  exit 1
fi

unset BAO_ROLE_ID BAO_SECRET_ID

[[ -s "$tmp" ]] || {
  rm -f "$tmp"
  echo "[ERROR] encrypted snapshot empty" >&2
  exit 1
}

mv "$tmp" "$out"
(cd "$BACKUP_DIR" && sha256sum "$snap.age" >"$snap.age.sha256")

echo "[OK] $out"

for remote in ${BACKUP_RCLONE_REMOTES:-}; do
  if rclone copy "$out" "$remote" && rclone copy "$out.sha256" "$remote"; then
    echo "[OK] uploaded to $remote"
  else
    echo "[ERROR] upload to $remote FAILED" >&2
  fi
done

## Prune local copies (remotes: use bucket lifecycle rules)
find "$BACKUP_DIR" -maxdepth 1 -type f -name 'openbao-*.snap.age' -printf '%T@ %p\0' |
  sort -z -rn |
  tail -z -n +$((KEEP + 1)) |
  while IFS= read -r -d '' entry; do
    old="${entry#* }"
    rm -f -- "$old" "$old.sha256"
  done
