#!/usr/bin/env bash
# scripts/offen-backup.sh -- trigger Offen backup(s) on chosen destinations
set -euo pipefail
cd "$(dirname "$0")/.."

COMPOSE_MAIN="${COMPOSE_MAIN:-compose.yml}"
OVERLAY_DIR="${OVERLAY_DIR:-overlays}"

available() {
  for f in "$OVERLAY_DIR"/offen-backup-*.yml; do
    [ -e "$f" ] || continue
    b=${f##*/offen-backup-}
    echo "${b%.yml}"
  done
}

help() {
  cat <<EOF
Usage:
  ${0##*/} [options] <destination>...

Options:
  -a, --all       Run every destination found in $OVERLAY_DIR/
  -l, --list      List available destinations and exit
  -n, --dry-run   Print the docker compose commands without running them
  -h, --help      Show this help and exit

Destinations:
$(available | sed 's/^/  /' | sed '/^$/d')
  (each maps to $OVERLAY_DIR/offen-backup-<name>.yml and service offen-<name>)

Examples:
  ${0##*/} wasabi          Back up to Wasabi only
  ${0##*/} wasabi dav      Back up to Wasabi, then WebDAV
  ${0##*/} -a              Back up to every destination
  ${0##*/} -n dav          Show the command for WebDAV without running it
EOF
}

dry=0
names=()

while [ $# -gt 0 ]; do
  case "$1" in
  -h | --help)
    help
    exit 0
    ;;
  -l | --list)
    available
    exit 0
    ;;
  -a | --all) mapfile -t names < <(available) ;;
  -n | --dry-run) dry=1 ;;
  -*)
    echo "Unknown option: $1" >&2
    echo >&2
    help >&2
    exit 1
    ;;
  *) names+=("$1") ;;
  esac
  shift
done

if [ ${#names[@]} -eq 0 ]; then
  help
  exit 1
fi

files=(-f "$COMPOSE_MAIN")
for n in "${names[@]}"; do
  f="$OVERLAY_DIR/offen-backup-$n.yml"
  [ -f "$f" ] || {
    echo "Unknown destination '$n' (no $f)" >&2
    exit 1
  }
  files+=(-f "$f")
done

overlay_services() {
  ## services the overlay adds on top of the main compose file
  comm -13 \
    <(docker compose -f "$COMPOSE_MAIN" config --services | sort) \
    <(docker compose -f "$COMPOSE_MAIN" -f "$1" config --services | sort)
}

for n in "${names[@]}"; do
  f="$OVERLAY_DIR/offen-backup-$n.yml"
  while read -r svc; do
    [ -n "$svc" ] || continue
    echo "==> $svc"
    cmd=(docker compose -f "$COMPOSE_MAIN" -f "$f" exec -T "$svc" backup)
    if [ "$dry" -eq 1 ]; then
      printf '%q ' "${cmd[@]}"
      echo
    else "${cmd[@]}"; fi
  done < <(overlay_services "$f")
done
