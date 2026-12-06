#!/usr/bin/env bash
set -euo pipefail

echo "Komodo webhook secret:"
openssl rand -hex 32
echo
