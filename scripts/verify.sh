#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_DIR}"

python -m unittest discover -s tests -v
bash -n deploy/install-mcp.sh
bash -n db/00-app-user.sh

if command -v docker >/dev/null 2>&1; then
  if [[ -f .env ]]; then
    docker compose config --quiet
  else
    echo "Skipping compose validation because .env is not configured."
  fi
fi
