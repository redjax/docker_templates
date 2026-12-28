#!/usr/bin/env bash
set -euo pipefail

######################################################################
# Run a command with KV v2 secrets exported as env vars.             #
#                                                                    #
# Usage: bao-run.sh [-d CRED_DIR] <kv-path> -- <command> [args...]   #
#   e.g.   bao-run.sh -d /etc/app1 app1/prod -- ./myscript.sh        #
#                                                                    #
# Needs curl & jq.                                                   #
#                                                                    #
# BAO_ADDR must point at the server (default http://127.0.0.1:8200). #
######################################################################

CRED_DIR="${BAO_CRED_DIR:-.}"
MOUNT="${BAO_KV_MOUNT:-secret}"

[[ "${1:-}" == "-d" ]] && {
  CRED_DIR="$2"
  shift 2
}

path="${1:?kv path required}"

shift

[[ "${1:-}" == "--" ]] && shift || {
  echo "usage: $0 [-d dir] <path> -- cmd" >&2
  exit 2
}

[[ $# -gt 0 ]] || {
  echo "no command given" >&2
  exit 2
}

ADDR="${BAO_ADDR:-http://127.0.0.1:8200}"

token="$(jq -n --rawfile r "$CRED_DIR/role_id" --rawfile s "$CRED_DIR/secret_id" \
  '{role_id:($r|rtrimstr("\n")), secret_id:($s|rtrimstr("\n"))}' |
  curl -fsS --data @- "$ADDR/v1/auth/approle/login" | jq -r .auth.client_token)"

data="$(curl -fsS -H "X-Vault-Token: $token" "$ADDR/v1/$MOUNT/data/$path" | jq -c .data.data)"

unset token

## Export each key as an env var, values kept out of argv/ps
while IFS= read -r -d '' kv; do export "${kv?}"; done \
  < <(jq -j 'to_entries[] | "\(.key)=\(.value|tostring)\u0000"' <<<"$data")

unset data

exec "$@"
