#!/usr/bin/env bash
set -euo pipefail

##########################################
# One-time backup setup                  #
#                                        #
# Creates age keypair & recipients file. #
##########################################

cd "$(dirname "$0")/.."

command -v age-keygen >/dev/null || {
  echo "[ERROR] age not installed (sudo apt install age)" >&2
  exit 1
}

umask 077
mkdir -p .backup backups

if [[ -f .backup/age.key ]]; then
  echo "[INFO] .backup/age.key exists, keeping it"
else
  age-keygen -o .backup/age.key 2>/dev/null
  echo "[OK] Created .backup/age.key"
fi

age-keygen -y .backup/age.key >backup-recipients.txt
echo "[OK] Wrote backup-recipients.txt (public key, safe to commit)"

touch .gitignore
for entry in .backup/ .approle/ backups/; do
  grep -qxF "$entry" .gitignore || echo "$entry" >>.gitignore
done

if [[ ! -f .approle/snapshot-agent/role_id ]]; then
  echo "[NEXT] Create the role: BAO_TOKEN=<admin token> ./scripts/approle-create.sh snapshot-agent"
fi

echo "[NOTE] Copy .backup/age.key somewhere off this machine once. Without it, backups cannot be decrypted."
