#!/usr/bin/env bash
set -euo pipefail

CONTAINER="${CONTAINER_NAME:-openbao}"
POLICY_DIR="${POLICY_DIR:-config/policies}"

: "${BAO_TOKEN:?export BAO_TOKEN first}"

export BAO_TOKEN

bx() {
  docker compose exec -T -e BAO_TOKEN "$CONTAINER" bao "$@"
}

usage() {
  cat <<EOF
Usage: $0 <command> [args]
  list                  List policies on the server and whether a local file exists
  show <name>           Print the policy as stored on the server
  diff <name>           Compare server policy with $POLICY_DIR/<name>.hcl
  usage <name>          List tokens that carry this policy
  delete <name> [-y]    Delete a policy (refuses root and default)
EOF
  exit 1
}

cmd="${1:-}"
shift || true

case "$cmd" in
list)
  printf 'POLICY\tLOCAL FILE\n'

  bx policy list | while read -r p; do
    [ -n "$p" ] || continue
    if [ -f "$POLICY_DIR/$p.hcl" ]; then f="yes"; else f="no"; fi
    printf '%s\t%s\n' "$p" "$f"
  done | column -t -s $'\t'
  ;;
show)
  [ $# -ge 1 ] || usage

  bx policy read "$1"
  ;;
diff)
  [ $# -ge 1 ] || usage

  f="$POLICY_DIR/$1.hcl"

  [ -f "$f" ] || {
    echo "No local file: $f"
    exit 1
  }

  if diff -u --label "server:$1" --label "local:$f" <(bx policy read "$1") "$f"; then
    echo "In sync."
  fi
  ;;
usage)
  [ $# -ge 1 ] || usage

  printf 'NAME\tPOLICIES\tEXPIRES\tACCESSOR\n'

  for a in $(bx list -format=json auth/token/accessors | jq -r '.[]?'); do
    bx token lookup -format=json -accessor "$a" 2>/dev/null |
      jq -r --arg p "$1" '.data | select(.policies | index($p)) |
          [(.display_name // "-"), (.policies|join(",")), (.expire_time // "never"), .accessor] | @tsv'
  done | column -t -s $'\t'
  ;;
delete)
  [ $# -ge 1 ] || usage
  name="$1"

  case "$name" in
  root | default)
    echo "Refusing to delete '$name'."
    exit 1
    ;;
  esac

  bx policy read "$name" >/dev/null || {
    echo "Policy '$name' not found."
    exit 1
  }

  if [ "${2:-}" != "-y" ]; then
    read -r -p "Delete policy '$name'? Tokens carrying it lose its access. [y/N] " ans

    [ "$ans" = "y" ] || {
      echo "Aborted."
      exit 1
    }
  fi

  bx policy delete "$name"

  echo "Deleted $name. Local file $POLICY_DIR/$name.hcl is untouched."
  ;;
*) usage ;;
esac
