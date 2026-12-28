#!/usr/bin/env bash
set -euo pipefail

##################################################
# Manage Openbao tokens.                         #
#                                                #
# Create, list, renew, revoke, and prune tokens. #
# Run with -h/--help to see usage menu.          #
##################################################

CONTAINER="${CONTAINER_NAME:-openbao}"

: "${BAO_TOKEN:?export BAO_TOKEN first (needs sudo on auth/token/accessors)}"
export BAO_TOKEN

bx() {
  docker compose exec -T -e BAO_TOKEN "$CONTAINER" bao "$@"
}

usage() {
  cat <<EOF
Usage:
  ${0##*/} <command> [args]

Arguments:
  list                                   List all tokens
  lookup <accessor>                      Show one token
  create <policy[,policy]> [name] [ttl]  Create an orphan token (default ttl 768h)
  renew <accessor> [increment]           Renew a token (e.g. 768h)
  revoke <accessor>                      Revoke token and its children
  revoke-orphans <accessor>              Revoke token, keep its children
  prune-expiring [days]                  List tokens expiring within N days (default 14)

Accepted units of time (for commands like create or renew):
  - ns (nanoseconds)
  - us (microseconds)
  - ms (milliseconds)
  - s (seconds)
  - m (minutes)
  - h (hours)
  - d (days)
EOF
}

list_rows() {
  for a in $(bx list -format=json auth/token/accessors | jq -r '.[]?'); do
    bx token lookup -format=json -accessor "$a" 2>/dev/null |
      jq -r '.data | [(.display_name // "-"), (.policies|join(",")), (.expire_time // "never"), .accessor] | @tsv'
  done
}

cmd="${1:-}"
shift || true

case "$cmd" in
list)
  {
    printf 'NAME\tPOLICIES\tEXPIRES\tACCESSOR\n'
    list_rows
  } | column -t -s $'\t'
  ;;
lookup)
  [ $# -ge 1 ] || usage
  bx token lookup -accessor "$1"
  ;;
create)
  [ $# -ge 1 ] || usage
  bx token create -orphan -policy="$1" -display-name="${2:-token}" -ttl="${3:-768h}"
  ;;
renew)
  [ $# -ge 1 ] || usage
  tok=$(bx token lookup -format=json -accessor "$1" | jq -r '.data.id // empty')

  [ -n "$tok" ] || {
    echo "Cannot resolve token from accessor"
    exit 1
  }

  bx token renew ${2:+-increment="$2"} "$tok"
  ;;
revoke)
  [ $# -ge 1 ] || usage

  pol=$(bx token lookup -format=json -accessor "$1" | jq -r '.data.policies | join(",")')

  case ",$pol," in *,root,*)
    echo "Refusing: token has the root policy. Revoke it manually if intended."
    exit 1
    ;;
  esac

  bx token revoke -accessor "$1"
  ;;
revoke-orphans)
  [ $# -ge 1 ] || usage

  bx token revoke -mode=orphan -accessor "$1"
  ;;
prune-expiring)
  days="${1:-14}"
  cutoff=$(date -u -d "+${days} days" +%s 2>/dev/null || date -u -v+"${days}"d +%s)

  list_rows | awk -F'\t' -v c="$cutoff" '$3!="never"{ cmd="date -u -d \""$3"\" +%s"; cmd | getline t; close(cmd); if (t<c) print }' | column -t -s $'\t'
  ;;
*)
  usage
  ;;
esac
