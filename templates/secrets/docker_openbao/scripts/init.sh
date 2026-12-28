#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/_lib.sh"

check_container

echo "Initializing with 5 key shares, threshold 3."
echo "Output is shown ONCE. Distribute each unseal key to a DIFFERENT location now."

read -r -p "Continue? [y/N] " yn

[[ "$yn" =~ ^[Yy]$ ]] || exit 0

"${DX[@]}" "$CONTAINER_NAME" bao operator init -key-shares=5 -key-threshold=3
