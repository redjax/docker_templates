#!/usr/bin/env bash
set -euo pipefail

#######################################################
# Decrypt a backup created with the backup.sh script. #
# Usage:                                              #
#   backup-decrypt.sh <file.snap.age> [out.snap]      #
#######################################################

cd "$(dirname "$0")/.."

in="${1:?encrypted file required}"
out="${2:-${in%.age}}"
key="${BACKUP_AGE_KEY:-.backup/age.key}"

[[ -f "$key" ]] || {
  echo "[ERROR] key $key missing" >&2
  exit 1
}

if [[ -f "${in}.sha256" ]]; then
  (cd "$(dirname "$in")" && sha256sum -c "$(basename "$in").sha256")
fi

umask 077
age -d -i "$key" -o "$out" "$in"

echo "[OK] $out"
