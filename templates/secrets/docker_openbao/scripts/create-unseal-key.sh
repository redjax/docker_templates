#!/usr/bin/env bash
set -euo pipefail

###############################################################################
# Create a static auto-unseal key (32 random bytes) in ./secrets              #
#                                                                             #
# Usage: ./scripts/unseal-key-create.sh [key-id]     (default id: YYYYMMDD-1) #
# Does not overwrite an existing key.                                         #
###############################################################################

cd "$(dirname "$0")/.."

id="${1:-$(date -u +%Y%m%d)-1}"
dir="./secrets"
file="$dir/unseal-$id.key"

[[ ! -e "$file" ]] || {
  echo "[ERROR] $file already exists, refusing to overwrite" >&2
  exit 1
}

umask 077
mkdir -p "$dir"
head -c 32 /dev/urandom >"$file"

[[ "$(wc -c <"$file")" -eq 32 ]] || {
  rm -f "$file"
  echo "[ERROR] key is not 32 bytes" >&2
  exit 1
}

# touch .gitignore
# grep -qxF 'secrets/' .gitignore || echo 'secrets/' >>.gitignore

echo "[OK] Created $file"
echo
echo "BACK THIS UP NOW IN A PASSWORD MANAGER OR OFFLINE DRIVE!!!"
echo
echo "Text form:"
base64 <"$file"
echo
echo "Add to your config file:"
cat <<EOF

seal "static" {
  current_key_id = "$id"
  current_key    = "file:///openbao/secrets/unseal-$id.key"
}
EOF
