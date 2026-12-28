#!/usr/bin/env bash
set -euo pipefail

###########################################################################################
# Usage: BAO_TOKEN=<admin token> approle-create.sh <app-name> [policy-name]               #
#                                                                                         #
# Writes .approle/<app>/role_id and secret_id (mode 600). Move them to the consumer host. #
###########################################################################################

source "$(dirname "$0")/_lib.sh"

check_container

: "${BAO_TOKEN:?export BAO_TOKEN with an admin token first}"

app="${1:?app name required}"
policy="${2:-$app}"

bx() {
  docker compose exec -T -e BAO_TOKEN "$CONTAINER_NAME" bao "$@"
}

bx auth list -format=json | jq -e '."approle/"' >/dev/null || bx auth enable approle

bx write "auth/approle/role/$app" \
  token_policies="$policy" token_ttl=15m token_max_ttl=1h \
  secret_id_ttl=0 secret_id_num_uses=0 bind_secret_id=true >/dev/null

umask 077
dir=".approle/$app"

mkdir -p "$dir"

bx read -field=role_id "auth/approle/role/$app/role-id" | tr -d '\r\n' >"$dir/role_id"
bx write -f -field=secret_id "auth/approle/role/$app/secret-id" | tr -d '\r\n' >"$dir/secret_id"

echo "Created AppRole '$app' (policy: $policy). Credentials in $dir/ -- keep secret_id private."
