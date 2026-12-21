# qwen-local

Run **Qwen** or **Muse Glimmer** locally from your terminal with `qwen`, `muse`, or `localai <model>` using **llama.cpp**, **OpenCode**, and local **MCP tools** (PDF/Office reading, Excel workbooks, and DuckDuckGo / optional SearXNG fallback web search) — on **Windows, macOS, and Linux**.

- **Private by default:** Prompts, code, and documents stay on `127.0.0.1` (`llama-server`). Session sharing is disabled.
- **Auto-compaction:** Handled by OpenCode when long conversations approach the context limit.
- **Clean lifecycle:** Each launcher starts `llama-server` on demand and stops the server it started when you exit OpenCode (unless `QWEN_KEEP=1` or `MUSE_KEEP=1`).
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

If an existing installation fails to connect to Excel or MarkItDown after an
OpenCode update, run `.\install.ps1 -McpOnly` from the clone. This updates
the MCP settings for OpenCode v2 and preserves your model, launcher, and
other configuration. Restart OpenCode afterward.

To add Muse and the unified `localai` command to an existing Windows Qwen
installation, run `.\install.ps1 -MuseOnly` from the clone. This preserves
your installed Qwen launcher and shared configuration. Use
`.\install.ps1 -LaunchersOnly` to route all three commands through the shared
launcher and adopt the same context options for `qwen`. The previous Qwen
launcher is backed up as `qwen-main.ps1.pre-localai.bak`.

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

### Muse Glimmer 1.5

Use a recent llama.cpp build with Muse Glimmer 1.5 vision and DFlash-2 support
(build 13550 or later was used for the Windows setup). Download the official
INT4 GGUF package into the model directory first. On Windows:

```powershell
uvx hf download meta-models/Muse-Glimmer-1.5-30B-GGUF --local-dir "$env:USERPROFILE\.local\share\qwen\models\muse-glimmer-1.5"
```

On macOS/Linux:

```bash
uvx hf download meta-models/Muse-Glimmer-1.5-30B-GGUF --local-dir "${XDG_DATA_HOME:-$HOME/.local/share}/qwen/models/muse-glimmer-1.5"
```

Close the other local model first if GPU memory is limited. Then run:

```bash
muse
# Or select a model through the shared launcher:
localai muse
localai qwen
muse --context 262144
localai muse --default-context 262144
```

Muse uses port 8081, a 65,536-token context, and its matching DFlash-2 draft
model by default. Both launchers use the same OpenCode configuration and MCP
servers. They select their provider dynamically for the OpenCode session.
The separate ports prevent a running Qwen server from being mistaken for Muse.
Use `--context <tokens>` before any OpenCode arguments to change the context
for a launch. The matching OpenCode model limit is set automatically. Exit an
existing server session before changing its context. `MUSE_CTX` and `QWEN_CTX`
can set a default per shell. Use `--default-context <tokens>` to save a model's
default across terminal sessions. This command updates the setting without
launching OpenCode. A one-time `--context` takes priority, followed by the shell
environment and the saved default.

| Variable | Default | Description |
| :--- | :--- | :--- |
| `MUSE_DIR` | `~/.local/share/qwen/models/muse-glimmer-1.5` | Directory containing the three official GGUF files |
| `MUSE_CTX` | `65536` | Context window size |
| `MUSE_NGL` | `99` | GPU layers to offload for both main and draft models |
| `MUSE_PORT` | `8081` | Muse server port |
| `MUSE_DFLASH` | `1` | Set to `0` to disable speculative decoding |
| `MUSE_KEEP` | *(unset)* | Set to `1` to keep Muse running after OpenCode exits |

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

Copyright (c) 2026 Saeed Amiri.

Licensed under the [Apache License, Version 2.0](LICENSE) (`Apache-2.0`).
