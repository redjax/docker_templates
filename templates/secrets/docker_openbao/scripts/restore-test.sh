#!/usr/bin/env bash
set -euo pipefail

########################################################################################
# Restore drill in a throwaway container.                                              #
#                                                                                      #
# Usage: restore-test.sh <snapshot.snap.age> <age-private-key-file>                    #
#                                                                                      #
# You will be asked for your ORIGINAL unseal keys: success = the snapshot + keys work. #
########################################################################################

source "$(dirname "$0")/_lib.sh"

snapfile="${1:?encrypted snapshot}"
idfile="${2:?age identity file}"

: "${OPENBAO_VERSION:?set OPENBAO_VERSION in .env}"

tmp="$(mktemp -d)"
name="openbao-restore-test"

cleanup() {
  docker rm -f "$name" >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT

mkdir -p "$tmp/config" "$tmp/data" "$tmp/snap"
chmod 777 "$tmp/data" "$tmp/snap"

age -d -i "$idfile" -o "$tmp/snap/restore.snap" "$snapfile"
chmod 644 "$tmp/snap/restore.snap"

cat >"$tmp/config/bao.hcl" <<'EOF'
storage "raft" {
  path    = "/openbao/data"
  node_id = "test"
}
listener "tcp" {
  address     = "0.0.0.0:8200"
  tls_disable = 1
}
api_addr     = "http://127.0.0.1:8200"
cluster_addr = "http://127.0.0.1:8201"
EOF

docker run -d --name "$name" -e BAO_ADDR=http://127.0.0.1:8200 \
  -v "$tmp/config:/etc/openbao:ro" -v "$tmp/data:/openbao/data" -v "$tmp/snap:/snap" \
  "openbao/openbao:$OPENBAO_VERSION" server -config=/etc/openbao/bao.hcl >/dev/null

sleep 4

bx() {
  docker exec -it "$name" bao "$@"
}

init="$(docker exec "$name" bao operator init -key-shares=1 -key-threshold=1 -format=json)"
docker exec "$name" bao operator unseal "$(jq -r '.unseal_keys_b64[0]' <<<"$init")" >/dev/null

tok="$(jq -r .root_token <<<"$init")"
docker exec -e BAO_TOKEN="$tok" "$name" bao operator raft snapshot restore -force /snap/restore.snap

echo "Snapshot restored. Now unseal with your ORIGINAL keys (threshold times)."

sleep 2

for _ in 1 2 3; do
  bx operator unseal || true
  [[ "$(docker exec "$name" bao status -format=json 2>/dev/null | jq -r .sealed)" == "false" ]] && break
done

if [[ "$(docker exec "$name" bao status -format=json | jq -r .sealed)" == "false" ]]; then
  echo "[PASS] Snapshot restored and unsealed with your original keys."
else
  echo "[FAIL] Still sealed." >&2
  exit 1
fi
