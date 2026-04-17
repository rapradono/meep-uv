#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT_DIR/.local/meep-env.sh"

if [[ ! -f "$ENV_FILE" ]]; then
    echo "Missing $ENV_FILE" >&2
    echo "Run ./scripts/install-meep-source.sh first." >&2
    exit 1
fi

# shellcheck disable=SC1090
source "$ENV_FILE"

cd "$ROOT_DIR"
exec uv run "$@"
