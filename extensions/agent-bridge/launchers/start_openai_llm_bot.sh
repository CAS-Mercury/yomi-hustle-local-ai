#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$SCRIPT_DIR/../python/examples/openai_llm_bot.py"

if [[ ! -f "$TARGET" ]]; then
  echo "[ERROR] Could not find openai_llm_bot.py at: $TARGET" >&2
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

echo "========================================================"
echo "YomiGeminekoAgentBridge - OpenAI-Compatible LLM Bot"
echo "========================================================"
echo "Example base URLs:"
echo "  OpenAI   : https://api.openai.com/v1"
echo "  DeepSeek : https://api.deepseek.com/v1"
echo "  Ollama   : http://127.0.0.1:11434/v1  (API key optional)"
echo

if [[ -z "${OPENAI_BASE_URL:-}" ]]; then
  read -r -p "OPENAI_BASE_URL [https://api.openai.com/v1]: " OPENAI_BASE_URL
fi
OPENAI_BASE_URL="${OPENAI_BASE_URL:-https://api.openai.com/v1}"

if [[ -z "${OPENAI_MODEL:-}" ]]; then
  read -r -p "OPENAI_MODEL [gpt-4o-mini]: " OPENAI_MODEL
fi
OPENAI_MODEL="${OPENAI_MODEL:-gpt-4o-mini}"

if [[ -z "${OPENAI_API_KEY:-}" ]]; then
  read -r -s -p "OPENAI_API_KEY (optional for Ollama/local, not saved to disk): " OPENAI_API_KEY
  echo
fi

if [[ -z "${YOMIH_SIDE:-}" ]]; then
  read -r -p "Side (p2 / p1 / both) [p2]: " YOMIH_SIDE
fi
YOMIH_SIDE="${YOMIH_SIDE:-p2}"

if [[ -z "${YOMIH_PORT:-}" ]]; then
  read -r -p "Port [18765]: " YOMIH_PORT
fi
YOMIH_PORT="${YOMIH_PORT:-18765}"

export OPENAI_BASE_URL OPENAI_MODEL OPENAI_API_KEY

echo
echo "Starting LLM bot:"
echo "  Endpoint : $OPENAI_BASE_URL"
echo "  Model    : $OPENAI_MODEL"
echo "  Bridge   : ws://127.0.0.1:$YOMIH_PORT (side=$YOMIH_SIDE)"
echo

exec python3 -X utf8 -u "$TARGET" --port "$YOMIH_PORT" --side "$YOMIH_SIDE" "$@"
