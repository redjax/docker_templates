#!/usr/bin/env bash
set -euo pipefail

##############################################################################################
# Backup Openbao                                                                             #
#                                                                                            #
# Nightly: raft snapshot -> age-encrypt -> copy to rclone remotes -> prune.                  #
#                                                                                            #
# Cron: 15 3 * * *  cd /path/to/docker_openbao && ./scripts/backup.sh >>logs/backup.log 2>&1 #
##############################################################################################

source "$(dirname "$0")/_lib.sh"
check_container

CRED_DIR="${BACKUP_CRED_DIR:-/etc/openbao-backup}"
RECIPIENTS="${BACKUP_AGE_RECIPIENTS:-./backup-recipients.txt}"
KEEP="${BACKUP_KEEP:-30}"
BACKUP_DIR="${OPENBAO_BACKUP_DIR:-./backups}"

command -v age >/dev/null || {
  echo "[ERROR] age not installed" >&2
  exit 1
}

[[ -f "$RECIPIENTS" ]] || {
  echo "[ERROR] recipients file $RECIPIENTS missing" >&2
  exit 1
}

ts="$(date -u +%Y%m%dT%H%M%SZ)"
snap="openbao-$ts.snap"
BAO_ROLE_ID="$(<"$CRED_DIR/role_id")"
BAO_SECRET_ID="$(<"$CRED_DIR/secret_id")"

export BAO_ROLE_ID BAO_SECRET_ID

docker compose exec -T -e BAO_ROLE_ID -e BAO_SECRET_ID "$CONTAINER_NAME" sh -c '
  set -e
  tok="$(bao write -field=token auth/approle/login role_id="$BAO_ROLE_ID" secret_id="$BAO_SECRET_ID")"
  BAO_TOKEN="$tok" bao operator raft snapshot save "/openbao/backups/'"$snap"'"
'

unset BAO_ROLE_ID BAO_SECRET_ID

umask 077

age -R "$RECIPIENTS" -o "$BACKUP_DIR/$snap.age" "$BACKUP_DIR/$snap"

rm -f "$BACKUP_DIR/$snap"

[[ -s "$BACKUP_DIR/$snap.age" ]] || {
  echo "[ERROR] encrypted snapshot empty" >&2
  exit 1
}

sha256sum "$BACKUP_DIR/$snap.age" >"$BACKUP_DIR/$snap.age.sha256"

echo "[OK] $BACKUP_DIR/$snap.age"

for remote in ${BACKUP_RCLONE_REMOTES:-}; do
  rclone copy "$BACKUP_DIR/$snap.age" "$remote" && rclone copy "$BACKUP_DIR/$snap.age.sha256" "$remote" &&
    echo "[OK] uploaded to $remote" || echo "[ERROR] upload to $remote FAILED" >&2
done

## Prune local copies (remotes: use bucket lifecycle rules)
ls -1t "$BACKUP_DIR"/openbao-*.snap.age 2>/dev/null | tail -n +$((KEEP + 1)) | while read -r old; do
  rm -f "$old" "$old.sha256"
done
