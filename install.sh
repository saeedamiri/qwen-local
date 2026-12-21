#!/usr/bin/env bash
# One-line macOS & Linux installer for qwen-local
# Usage (from clone): ./install.sh [--force]
# Usage (remote):     curl -fsSL https://raw.githubusercontent.com/saeedamiri/qwen-local/main/install.sh | bash
set -euo pipefail

FORCE=0
REPO="${QWEN_LOCAL_REPO:-saeedamiri/qwen-local}"
BRANCH="${QWEN_LOCAL_BRANCH:-main}"
for arg in "$@"; do
  case "$arg" in
    --force|-f) FORCE=1 ;;
  esac
done

BIN_DIR="$HOME/.local/bin"
STATE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/qwen"
MCP_DIR="${STATE_DIR}/mcp"
SX_DIR="${STATE_DIR}/searxng"
mkdir -p "$BIN_DIR" "$MCP_DIR" "$SX_DIR"

SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
LOCAL_MODE=0
if [[ -n "$SCRIPT_DIR" && -f "${SCRIPT_DIR}/bin/qwen" ]]; then
  LOCAL_MODE=1
fi
RAW_BASE="https://raw.githubusercontent.com/${REPO}/${BRANCH}"

install_asset() {
  local rel="$1"
  local dest="$2"
  if [[ "$LOCAL_MODE" -eq 1 ]]; then
    cp "${SCRIPT_DIR}/${rel}" "$dest"
  else
    curl -fsSL "${RAW_BASE}/${rel}" -o "$dest"
  fi
}

echo "Installing qwen-local..."
install_asset "bin/qwen"                   "${BIN_DIR}/qwen"
install_asset "bin/muse"                   "${BIN_DIR}/muse"
install_asset "bin/localai"                "${BIN_DIR}/localai"
chmod +x "${BIN_DIR}/qwen" "${BIN_DIR}/muse" "${BIN_DIR}/localai"
install_asset "mcp/websearch_fallback.py"  "${MCP_DIR}/websearch_fallback.py"
install_asset "searxng/docker-compose.yml" "${SX_DIR}/docker-compose.yml"
install_asset "searxng/settings.yml"       "${SX_DIR}/settings.yml"

CFG_PATH="${STATE_DIR}/opencode.json"
if [[ "$FORCE" -eq 1 || ! -f "$CFG_PATH" ]]; then
  TPL_PATH="${STATE_DIR}/opencode.template.json"
  install_asset "config/opencode.template.json" "$TPL_PATH"
  WS_PATH="${MCP_DIR}/websearch_fallback.py"
  sed "s|__WEBSEARCH_SCRIPT__|${WS_PATH}|g" "$TPL_PATH" > "$CFG_PATH"
  rm -f "$TPL_PATH"
  echo "Wrote ${CFG_PATH}"
else
  echo "Keeping existing ${CFG_PATH} (pass --force to overwrite)."
fi

# Dependency checks
if ! command -v opencode >/dev/null 2>&1; then
  if command -v npm >/dev/null 2>&1; then
    echo "Installing opencode-ai via npm..."
    npm install -g opencode-ai
  else
    echo "Missing: opencode-ai (install Node.js, then run: npm install -g opencode-ai)"
  fi
fi

if ! command -v uv >/dev/null 2>&1; then
  echo "Missing: uv (needed for MCP tools). Install: curl -LsSf https://astral.sh/uv/install.sh | sh"
fi

if ! command -v llama-server >/dev/null 2>&1; then
  if [[ "$(uname -s)" == "Darwin" ]]; then
    echo "Missing: llama-server. Install on macOS with: brew install llama.cpp"
  else
    echo "Missing: llama-server. Install llama.cpp from https://github.com/ggml-org/llama.cpp/releases"
  fi
fi

case ":$PATH:" in
  *":${BIN_DIR}:"*) ;;
  *)
    echo ""
    echo "Add ~/.local/bin to your PATH (e.g. in ~/.zshrc or ~/.bashrc):"
    echo '  export PATH="$HOME/.local/bin:$PATH"'
    ;;
esac

echo ""
echo "Done! Open a terminal in a project folder and run: qwen or muse"
