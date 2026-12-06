#!/usr/bin/env bash
set -euo pipefail

if ! command -v docker >/dev/null 2>&1; then
  echo "[ERROR] Docker is not installed" >&2
  exit 1
fi

# renovate: datasource=docker depName=renovate/renovate
RENOVATE_VERSION="${RENOVATE_VERSION:-43.244.3}"
RENOVATE_CONFIG="renovate.json"

usage() {
  cat <<EOF
Usage:
  ${0##*/} [OPTIONS]

Options:
  -f, --config-file       Path to a renovate.json to parse.
  -v, --renovate-version  Run a specific version, or 'latest'
  -h, --help              Show this help menu

Examples:
  ${0##*/}
  ${0##*/} -f ./config/renovate.json
  ${0##*/} -v latest
  ${0##*/} -v 43.244.3
EOF
}

while [[ $# -gt 0 ]]; do
  case $1 in
  -f | --config-file)
    RENOVATE_CONFIG="${2}"
    shift 2
    ;;
  -v | --renovate-version)
    RENOVATE_VERSION="${2}"
    shift 2
    ;;
  -h | --help)
    usage
    exit 1
    ;;
  esac
done

if [[ -z "${RENOVATE_CONFIG}" ]]; then
  echo "[ERROR] Missing --config-file" >&2

  usage
  exit 1
fi

if [[ -z "${RENOVATE_VERSION}" ]]; then
  echo "[ERROR] Missing --renovate-version" >&2

  usage
  exit 1
fi

echo
echo "Checking Renovate config file: ${RENOVATE_CONFIG}"
echo "Using Renovate tag: renovate/renovate:${RENOVATE_VERSION}"
echo

docker run --rm -v "$PWD:/repo" -w /repo "renovate/renovate:${RENOVATE_VERSION}" \
  renovate-config-validator --strict "${RENOVATE_CONFIG}"
