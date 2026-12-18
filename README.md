# qwen-local

Run **Qwen** locally from your terminal with a single command (`qwen`) using **llama.cpp**, **OpenCode**, and local **MCP tools** (PDF/Office reading, Excel workbooks, and DuckDuckGo / optional SearXNG fallback web search) — on **Windows, macOS, and Linux**.

- **Private by default:** Prompts, code, and documents stay on `127.0.0.1` (`llama-server`). Session sharing is disabled.
- **Auto-compaction:** Handled by OpenCode when long conversations approach the context limit.
- **Clean lifecycle:** `qwen` starts `llama-server` on demand and stops it automatically when you exit OpenCode (unless `QWEN_KEEP=1`).
- **Built-in document & fallback search tools:**
  - `markitdown-mcp` — PDF, Word, PowerPoint, and Excel to Markdown
  - `excel-mcp-server` — read and edit `.xlsx` workbooks
  - `websearch-fallback` — DuckDuckGo search (no API key) when OpenCode's built-in Exa search hits rate limits, with automatic local SearXNG support if you start it

## Prerequisites

1. **llama.cpp** (`llama-server` on `PATH`):
   - **Windows:** Download a release from [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp/releases) (or `winget install ggml.llamacpp`) and add it to `PATH`.
   - **macOS:** `brew install llama.cpp`
   - **Linux:** Download a release or build from [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp).
2. **Node.js** (for `opencode-ai` — the installer runs `npm install -g opencode-ai` automatically if missing).
3. **uv** (for running Python MCP servers cleanly with `uv` / `uvx`):
   - **Windows:** `irm https://astral.sh/uv/install.ps1 | iex`
   - **macOS / Linux:** `curl -LsSf https://astral.sh/uv/install.sh | sh`

## Install

### Windows (PowerShell)
```powershell
irm https://raw.githubusercontent.com/saeedamiri/qwen-local/main/install.ps1 | iex
```
*(Or clone this repo and run `.\install.ps1`.)*

### macOS & Linux
```bash
curl -fsSL https://raw.githubusercontent.com/saeedamiri/qwen-local/main/install.sh | bash
```
*(Or clone this repo and run `./install.sh`.)*

## Usage

Open a terminal inside any project directory (avoid running from your home directory so OpenCode doesn't scan your entire home folder) and run:

```bash
qwen
```

On the first run, `llama-server` downloads and caches the default Qwen GGUF from Hugging Face, then launches OpenCode connected to `http://127.0.0.1:8080/v1`.

### Environment Overrides

| Variable | Default | Description |
| :--- | :--- | :--- |
| `QWEN_HF` | `ggml-org/Qwen4-35B-A3B-GGUF:Q4_K_M` | Hugging Face GGUF repo (change to a smaller model on 16 GB RAM machines) |
| `QWEN_MODEL` | *(unset)* | Local `.gguf` path (overrides `QWEN_HF`) |
| `QWEN_MMPROJ` | *(unset)* | Optional local vision projector `.gguf` (used with `QWEN_MODEL`) |
| `QWEN_CTX` | `131072` | Context window size (e.g. `300000` on 32 GB+ machines, `32768` on 16 GB) |
| `QWEN_NGL` | `99` | GPU layers to offload |
| `QWEN_PORT` | `8080` | Local port for `llama-server` |
| `QWEN_KEEP` | *(unset)* | Set to `1` to keep `llama-server` running after exiting OpenCode |
| `LLAMA_SERVER` | *(auto)* | Explicit path to `llama-server` binary |

Example (PowerShell):
```powershell
$env:QWEN_CTX = "300000"
$env:QWEN_KEEP = "1"
qwen
```

Example (macOS / Linux):
```bash
QWEN_CTX=300000 QWEN_KEEP=1 qwen
```

## Optional: Local SearXNG (Zero-Limit Search)

By default, `websearch-fallback` uses DuckDuckGo (no Docker, no extra RAM). If DuckDuckGo ever throttles you, start the included local SearXNG container — `websearch-fallback` automatically detects `http://127.0.0.1:8888` with no config changes:

```bash
cd ~/.local/share/qwen/searxng
docker compose up -d
# Stop it when done to free memory:
docker compose down
```

## Windows PowerShell Note

`qwen` runs via `qwen.cmd` so it works even if PowerShell's default execution policy blocks `.ps1` scripts. If you also want to run `opencode` or `npm` directly without `.cmd`, run once:

```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
```

## License

MIT
