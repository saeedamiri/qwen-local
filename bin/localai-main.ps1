# Usage: localai qwen|muse [--context tokens | --default-context tokens] [opencode args...]
$ErrorActionPreference = 'Stop'

if ($args.Count -eq 0 -or $args[0] -notin @('qwen', 'muse')) {
    Write-Host 'Usage: localai qwen|muse [--context tokens | --default-context tokens] [opencode args...]'
    exit 1
}
$modelName = $args[0].ToLowerInvariant()
$opencodeArgs = @($args | Select-Object -Skip 1)
$contextOverride = $null
$saveDefault = $false
if ($opencodeArgs.Count -gt 0 -and $opencodeArgs[0] -in @('--context', '--default-context')) {
    $saveDefault = $opencodeArgs[0] -eq '--default-context'
    if ($opencodeArgs.Count -lt 2) { throw "Specify a token count after $($opencodeArgs[0])." }
    $contextOverride = [int]$opencodeArgs[1]
    $opencodeArgs = @($opencodeArgs | Select-Object -Skip 2)
} elseif ($opencodeArgs.Count -gt 0 -and $opencodeArgs[0] -match '^--(default-context|context)=(.*)$') {
    $saveDefault = $Matches[1] -eq 'default-context'
    $contextOverride = [int]$Matches[2]
    $opencodeArgs = @($opencodeArgs | Select-Object -Skip 1)
}
if ($null -ne $contextOverride -and $contextOverride -lt 2) { throw 'Context size must be at least two tokens.' }
$state = Join-Path $env:USERPROFILE '.local\share\qwen'
$configPath = Join-Path $state 'opencode.json'
$contextFile = Join-Path $state "$modelName.context"
if (-not (Test-Path -LiteralPath $configPath)) {
    throw "OpenCode configuration is missing at $configPath. Run the installer first."
}
if ($saveDefault) {
    if ($opencodeArgs.Count -gt 0) { throw '--default-context sets the saved default; run the launcher separately to start OpenCode.' }
    Set-Content -LiteralPath $contextFile -Value $contextOverride -Encoding ASCII
    Write-Host "Saved default context for $modelName`: $contextOverride tokens."
    exit 0
}
$savedContext = if (Test-Path -LiteralPath $contextFile) { [int](Get-Content -LiteralPath $contextFile -Raw) } else { $null }
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json

$llamaBin = $env:LLAMA_SERVER
if (-not $llamaBin) {
    $llamaBin = (Get-Command llama-server.exe -ErrorAction SilentlyContinue).Source
    if (-not $llamaBin -and (Test-Path 'C:\llama.cpp\llama-server.exe')) {
        $llamaBin = 'C:\llama.cpp\llama-server.exe'
    }
}
if (-not $llamaBin -or -not (Test-Path -LiteralPath $llamaBin)) {
    throw 'llama-server.exe not found. Add llama.cpp to PATH or set LLAMA_SERVER.'
}
$opencodeBin = (Get-Command opencode.cmd -ErrorAction SilentlyContinue).Source
if (-not $opencodeBin) { $opencodeBin = (Get-Command opencode -ErrorAction SilentlyContinue).Source }
if (-not $opencodeBin) { throw 'opencode not found. Install OpenCode and add it to PATH.' }

$srvArgs = @()
if ($modelName -eq 'muse') {
    $modelDir = if ($env:MUSE_DIR) { $env:MUSE_DIR } else { Join-Path $state 'models\muse-glimmer-1.5' }
    $model = Join-Path $modelDir 'Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf'
    $mmproj = Join-Path $modelDir 'mmproj-Muse-Glimmer-1.5-30B-INT4.gguf'
    $draft = Join-Path $modelDir 'dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf'
    $ctx = if ($env:MUSE_CTX) { [int]$env:MUSE_CTX } elseif ($savedContext) { $savedContext } else { 65536 }
    $port = if ($env:MUSE_PORT) { [int]$env:MUSE_PORT } else { 8081 }
    $ngl = if ($env:MUSE_NGL) { $env:MUSE_NGL } else { '99' }
    $keep = $env:MUSE_KEEP
    $displayName = 'Muse Glimmer 1.5 30B'
    $logPrefix = 'muse-server'
    $requiredFiles = @($model, $mmproj)
    $srvArgs += @('-m', $model, '--mmproj', $mmproj, '-np', '1', '-ctk', 'f16', '-ctv', 'f16')
    if ($env:MUSE_DFLASH -ne '0') {
        $requiredFiles += $draft
        $srvArgs += @('-md', $draft, '--spec-type', 'draft-dflash2', '--spec-draft-n-max', '15', '-ngld', $ngl)
    }
    foreach ($file in $requiredFiles) {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "Muse model file missing: $file. Download meta-models/Muse-Glimmer-1.5-30B-GGUF to $modelDir."
        }
    }
} else {
    $configuredContext = $config.provider.qwen.models.qwen.limit.context
    if (-not $configuredContext) { $configuredContext = $config.providers.qwen.models.qwen.limit.context }
    $ctx = if ($env:QWEN_CTX) { [int]$env:QWEN_CTX } elseif ($savedContext) { $savedContext } elseif ($configuredContext) { [int]$configuredContext } else { 131072 }
    $port = if ($env:QWEN_PORT) { [int]$env:QWEN_PORT } else { 8080 }
    $ngl = if ($env:QWEN_NGL) { $env:QWEN_NGL } else { '99' }
    $keep = $env:QWEN_KEEP
    $displayName = $config.provider.qwen.models.qwen.name
    if (-not $displayName) { $displayName = $config.providers.qwen.models.qwen.name }
    if (-not $displayName) { $displayName = 'Local Qwen' }
    $logPrefix = 'server'
    $hf = if ($env:QWEN_HF) { $env:QWEN_HF } else { 'ggml-org/Qwen4-35B-A3B-GGUF:Q4_K_M' }
    $model = $env:QWEN_MODEL
    $mmproj = $env:QWEN_MMPROJ
    if (-not $model -and -not $env:QWEN_HF) {
        $snapshots = Join-Path $env:USERPROFILE '.cache\huggingface\hub\models--ggml-org--Qwen4-35B-A3B-GGUF\snapshots'
        $cached = Get-ChildItem -LiteralPath $snapshots -Directory -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Where-Object {
                Test-Path -LiteralPath (Join-Path $_.FullName 'Qwen4-35B-A3B-Q4_K_M-00001-of-00003.gguf')
            } | Select-Object -First 1
        if ($cached) {
            $model = Join-Path $cached.FullName 'Qwen4-35B-A3B-Q4_K_M-00001-of-00003.gguf'
            $projector = Join-Path $cached.FullName 'mmproj-Qwen4-35B-A3B-Q8_0.gguf'
            if (-not $mmproj -and (Test-Path -LiteralPath $projector)) { $mmproj = $projector }
        }
    }
    if ($model) {
        $srvArgs += @('-m', $model)
        if ($mmproj) { $srvArgs += @('--mmproj', $mmproj) }
    } else {
        $srvArgs += @('-hf', $hf)
    }
    $srvArgs += @('-ctk', 'q8_0', '-ctv', 'q8_0')
}
if ($null -ne $contextOverride) { $ctx = $contextOverride }
if ($ctx -lt 2 -or $port -lt 1 -or $port -gt 65535) { throw 'Invalid context size or server port.' }
$base = "http://127.0.0.1:$port"
$srvArgs += @('--alias', $modelName, '--jinja', '-c', $ctx, '-ngl', $ngl, '-fa', 'on', '--host', '127.0.0.1', '--port', $port)

function Test-Server {
    try { (Invoke-WebRequest "$base/health" -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 }
    catch { $false }
}

function Confirm-ServerModel {
    $models = (Invoke-RestMethod "$base/v1/models" -TimeoutSec 5).data
    if (-not ($models | Where-Object { $_.id -eq $modelName -or $_.aliases -contains $modelName })) {
        throw "The server on port $port does not serve '$modelName'. Stop it or select another port."
    }
    $actualContext = (Invoke-RestMethod "$base/props" -TimeoutSec 5).default_generation_settings.n_ctx
    # llama.cpp rounds context allocations up to a backend alignment boundary.
    if ($actualContext -and ($actualContext -lt $ctx -or $actualContext -gt ($ctx + 255))) {
        throw "The server on port $port has a $actualContext-token context, but $ctx was requested. Exit its current session and relaunch with --context $ctx."
    }
}

$started = $null
$ready = $false
try {
    if (-not (Test-Server)) {
        Write-Host "Starting $displayName (context=$ctx, port=$port) ..." -ForegroundColor Cyan
        $quotedArgs = $srvArgs | ForEach-Object { '"' + $_ + '"' }
        $started = Start-Process -FilePath $llamaBin -ArgumentList $quotedArgs -WindowStyle Hidden `
            -RedirectStandardOutput (Join-Path $state "$logPrefix.out.log") `
            -RedirectStandardError (Join-Path $state "$logPrefix.err.log") -PassThru
        $deadline = (Get-Date).AddMinutes(15)
        while (-not (Test-Server)) {
            if ($started.HasExited) { throw "llama-server exited early. See $state\$logPrefix.err.log" }
            if ((Get-Date) -gt $deadline) { throw "Timed out loading $displayName. See $state\$logPrefix.err.log" }
            Start-Sleep -Seconds 2
        }
    }
    Confirm-ServerModel
    $ready = $true

    # Keep one shared configuration and overlay the chosen provider for this process.
    $env:OPENCODE_CONFIG = $configPath
    $env:OPENCODE_CONFIG_CONTENT = @{
        model = "$modelName/$modelName"
        provider = @{
            $modelName = @{
                npm = '@ai-sdk/openai-compatible'
                name = "$displayName (llama.cpp)"
                options = @{ baseURL = "$base/v1"; apiKey = 'none' }
                models = @{
                    $modelName = @{
                        name = $displayName
                        tool_call = $true
                        modalities = @{ input = @('text', 'image'); output = @('text') }
                        limit = @{ context = $ctx; output = [Math]::Min(16384, $ctx - 1) }
                    }
                }
            }
        }
    } | ConvertTo-Json -Depth 10 -Compress

    $ocFlags = @()
    if (-not ($opencodeArgs | Where-Object { $_ -eq '--standalone' -or $_ -match '^--server($|=)' }) -and
        ((& $opencodeBin --help 2>&1 | Out-String) -match '--standalone')) {
        $ocFlags += '--standalone'
    }
    & $opencodeBin @ocFlags @opencodeArgs
    exit $LASTEXITCODE
} finally {
    if ($started -and (-not $ready -or -not $keep) -and -not $started.HasExited) {
        Stop-Process -Id $started.Id -Force -ErrorAction SilentlyContinue
        Write-Host 'llama-server stopped.' -ForegroundColor DarkGray
    }
}
