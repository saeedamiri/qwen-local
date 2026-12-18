# qwen: start llama-server (Qwen) if needed, then open OpenCode against it.
# Usage: qwen [opencode args...]
# Env overrides:
#   QWEN_HF       Hugging Face repo[:quant] (default: ggml-org/Qwen4-35B-A3B-GGUF:Q4_K_M)
#   QWEN_MODEL    Path to local .gguf file (overrides QWEN_HF)
#   QWEN_MMPROJ   Optional path to local mmproj .gguf file (used with QWEN_MODEL)
#   QWEN_CTX      Context size (default: 131072; set 300000 on 32GB+ machines)
#   QWEN_NGL      GPU layers to offload (default: 99)
#   QWEN_PORT     Server port (default: 8080)
#   QWEN_KEEP     Set to 1 to keep llama-server running after exiting OpenCode
#   LLAMA_SERVER  Explicit path to llama-server.exe
$ErrorActionPreference = 'Stop'

$hf     = if ($env:QWEN_HF)   { $env:QWEN_HF }   else { 'ggml-org/Qwen4-35B-A3B-GGUF:Q4_K_M' }
$model  = $env:QWEN_MODEL
$mmproj = $env:QWEN_MMPROJ
$ctx    = if ($env:QWEN_CTX)  { $env:QWEN_CTX }  else { '131072' }
$ngl    = if ($env:QWEN_NGL)  { $env:QWEN_NGL }  else { '99' }
$port   = if ($env:QWEN_PORT) { $env:QWEN_PORT } else { '8080' }

$llamaBin = $env:LLAMA_SERVER
if (-not $llamaBin) {
    $cmd = Get-Command llama-server.exe -ErrorAction SilentlyContinue
    if ($cmd) { $llamaBin = $cmd.Source }
    elseif (Test-Path 'C:\llama.cpp\llama-server.exe') { $llamaBin = 'C:\llama.cpp\llama-server.exe' }
}
if (-not $llamaBin -or -not (Test-Path $llamaBin)) {
    Write-Host "llama-server.exe not found. Add llama.cpp to PATH or set `$env:LLAMA_SERVER." -ForegroundColor Red
    exit 1
}

$opencodeBin = (Get-Command opencode.cmd -ErrorAction SilentlyContinue).Source
if (-not $opencodeBin) { $opencodeBin = (Get-Command opencode -ErrorAction SilentlyContinue).Source }
if (-not $opencodeBin) {
    Write-Host "opencode not found. Install with: npm.cmd install -g opencode-ai" -ForegroundColor Red
    exit 1
}

$state = Join-Path $env:USERPROFILE '.local\share\qwen'
New-Item -ItemType Directory -Force $state | Out-Null
$base = "http://127.0.0.1:$port"

function Test-Server {
    try { (Invoke-WebRequest "$base/health" -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 }
    catch { $false }
}

$started = $null
if (-not (Test-Server)) {
    $srvArgs = @()
    if ($model) {
        $srvArgs += @('-m', $model)
        if ($mmproj) { $srvArgs += @('--mmproj', $mmproj) }
        Write-Host "Starting llama-server (model=$model, ctx=$ctx) ..." -ForegroundColor Cyan
    } else {
        $srvArgs += @('-hf', $hf)
        Write-Host "Starting llama-server (hf=$hf, ctx=$ctx) ... first run downloads & loads the model." -ForegroundColor Cyan
    }
    $srvArgs += @(
        '--alias', 'qwen', '--jinja',
        '-c', $ctx, '-ngl', $ngl, '-fa', 'on', '-ctk', 'q8_0', '-ctv', 'q8_0',
        '--host', '127.0.0.1', '--port', $port
    )

    $started = Start-Process -FilePath $llamaBin -ArgumentList $srvArgs -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $state 'server.out.log') `
        -RedirectStandardError  (Join-Path $state 'server.err.log') -PassThru

    $deadline = (Get-Date).AddMinutes(15)
    while (-not (Test-Server)) {
        if ($started.HasExited) {
            Write-Host "llama-server exited early. See $state\server.err.log" -ForegroundColor Red
            exit 1
        }
        if ((Get-Date) -gt $deadline) {
            Write-Host "Timed out waiting for llama-server. See $state\server.err.log" -ForegroundColor Red
            Stop-Process -Id $started.Id -Force -ErrorAction SilentlyContinue
            exit 1
        }
        Start-Sleep -Seconds 2
    }
}

$env:OPENCODE_CONFIG = Join-Path $state 'opencode.json'
$ocArgs = @()
if ($args.Count -eq 0 -and ((& $opencodeBin --help 2>&1 | Out-String) -match '--standalone')) {
    $ocArgs += '--standalone'
}

try {
    & $opencodeBin @ocArgs @args
} finally {
    if ($started -and -not $env:QWEN_KEEP) {
        Stop-Process -Id $started.Id -Force -ErrorAction SilentlyContinue
        Write-Host "llama-server stopped." -ForegroundColor DarkGray
    }
}
