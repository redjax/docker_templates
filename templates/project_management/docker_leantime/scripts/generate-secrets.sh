#!/usr/bin/env bash
set -euo pipefail

umask 077

gen() {
  head -c "$1" /dev/urandom | base64 | tr -dc 'A-Za-z0-9'
}

cat <<EOF
LEANTIME_SESSION_PASSWORD=$(gen 48)
MYSQL_ROOT_PASSWORD=$(gen 48)
MYSQL_PASSWORD=$(gen 32)
EOF
