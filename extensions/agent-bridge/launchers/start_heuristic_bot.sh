#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$SCRIPT_DIR/../python/examples/heuristic_bot.py"

if [[ ! -f "$TARGET" ]]; then
  echo "[ERROR] Could not find heuristic_bot.py at: $TARGET" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "[ERROR] python3 (3.10+) was not found on PATH." >&2
  exit 1
fi

python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)' || {
  echo "[ERROR] Python 3.10 or newer is required." >&2
  exit 1
}

echo "Starting heuristic bot on ws://127.0.0.1:18765 (side=p2)..."
exec python3 -X utf8 -u "$TARGET" --port 18765 --side p2 "$@"
