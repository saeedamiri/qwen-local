# One-line Windows installer for qwen-local
# Usage (from clone): .\install.ps1 [-Force|-McpOnly|-MuseOnly|-LaunchersOnly]
# Usage (remote):     irm https://raw.githubusercontent.com/saeedamiri/qwen-local/main/install.ps1 | iex
param(
    [switch]$Force,
    [switch]$McpOnly,
    [switch]$MuseOnly,
    [switch]$LaunchersOnly,
    [string]$Repo = 'saeedamiri/qwen-local',
    [string]$Branch = 'main'
)
$ErrorActionPreference = 'Stop'

$binDir   = Join-Path $env:USERPROFILE '.local\bin'
$stateDir = Join-Path $env:USERPROFILE '.local\share\qwen'
$mcpDir   = Join-Path $stateDir 'mcp'
$sxDir    = Join-Path $stateDir 'searxng'
$cfgPath  = Join-Path $stateDir 'opencode.json'

if ($McpOnly) {
    if (-not (Test-Path -LiteralPath $cfgPath)) {
        throw "No existing Qwen configuration at $cfgPath. Run the installer first."
    }
    $cfg = Get-Content -LiteralPath $cfgPath -Raw | ConvertFrom-Json
    if (-not $cfg.mcp) {
        throw "The Qwen configuration has no MCP servers."
    }
    if (-not $cfg.mcp.PSObject.Properties['servers']) {
        # OpenCode v2 ignores protocol pins in the old top-level MCP layout.
        $servers = $cfg.mcp
        foreach ($property in $servers.PSObject.Properties) {
            $server = $property.Value
            if ($server.PSObject.Properties['enabled']) {
                $server | Add-Member -NotePropertyName 'disabled' -NotePropertyValue (-not $server.enabled) -Force
                $server.PSObject.Properties.Remove('enabled')
            }
        }
        $cfg.mcp = [pscustomobject]@{ servers = $servers }
    }
    foreach ($name in 'excel', 'markitdown') {
        $server = $cfg.mcp.servers.$name
        if ($server -and $server.type -eq 'local') {
            # A fresh legacy handshake avoids the race in OpenCode's automatic protocol probe.
            if ($server.protocol -ne 'legacy') {
                $server | Add-Member -NotePropertyName 'protocol' -NotePropertyValue 'legacy' -Force
            }
            if (-not $server.timeout) {
                $server | Add-Member -NotePropertyName 'timeout' -NotePropertyValue ([pscustomobject]@{ startup = 60000 }) -Force
            } elseif ($server.timeout -is [pscustomobject] -and -not $server.timeout.startup) {
                $server.timeout | Add-Member -NotePropertyName 'startup' -NotePropertyValue 60000 -Force
            }
        }
    }
    $json = $cfg | ConvertTo-Json -Depth 100
    $tempPath = "$cfgPath.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tempPath, $json + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
        [IO.File]::Replace($tempPath, $cfgPath, [System.Management.Automation.Language.NullString]::Value)
    } finally {
        if (Test-Path -LiteralPath $tempPath) { Remove-Item -LiteralPath $tempPath -Force }
    }
    Write-Host "Updated MCP configuration in $cfgPath" -ForegroundColor Green
    return
}

New-Item -ItemType Directory -Force $binDir, $mcpDir, $sxDir | Out-Null

$scriptRoot = $PSScriptRoot
$localMode  = $scriptRoot -and (Test-Path (Join-Path $scriptRoot 'bin\qwen-main.ps1'))
$rawBase    = "https://raw.githubusercontent.com/$Repo/$Branch"

function Install-Asset($relPath, $destPath) {
    if ($localMode) {
        Copy-Item (Join-Path $scriptRoot $relPath) $destPath -Force
    } else {
        $url = "$rawBase/$($relPath -replace '\\','/')"
        Invoke-WebRequest -Uri $url -OutFile $destPath -UseBasicParsing
    }
}

Write-Host "Installing qwen-local..." -ForegroundColor Cyan
if (($MuseOnly -or $LaunchersOnly) -and -not (Test-Path -LiteralPath $cfgPath)) {
    throw "No existing Qwen configuration at $cfgPath. Run the full installer first."
}
Install-Asset 'bin\localai-main.ps1'        (Join-Path $binDir 'localai-main.ps1')
Install-Asset 'bin\localai.cmd'             (Join-Path $binDir 'localai.cmd')
Install-Asset 'bin\muse.cmd'                (Join-Path $binDir 'muse.cmd')
if ($MuseOnly) {
    Write-Host 'Installed muse and localai alongside your existing qwen command.' -ForegroundColor Green
    return
}
if ($LaunchersOnly) {
    $previousLauncher = Join-Path $binDir 'qwen-main.ps1'
    $backupLauncher = Join-Path $binDir 'qwen-main.ps1.pre-localai.bak'
    if ((Test-Path -LiteralPath $previousLauncher) -and -not (Test-Path -LiteralPath $backupLauncher)) {
        Copy-Item -LiteralPath $previousLauncher -Destination $backupLauncher
    }
}
Install-Asset 'bin\qwen.cmd'                (Join-Path $binDir 'qwen.cmd')
Install-Asset 'bin\qwen-main.ps1'           (Join-Path $binDir 'qwen-main.ps1')
if ($LaunchersOnly) {
    Write-Host 'Installed the shared launchers. Existing model and MCP configuration preserved.' -ForegroundColor Green
    return
}
Install-Asset 'mcp\websearch_fallback.py'   (Join-Path $mcpDir 'websearch_fallback.py')
Install-Asset 'searxng\docker-compose.yml'  (Join-Path $sxDir 'docker-compose.yml')
Install-Asset 'searxng\settings.yml'        (Join-Path $sxDir 'settings.yml')

if ($Force -or -not (Test-Path $cfgPath)) {
    $tplPath = Join-Path $stateDir 'opencode.template.json'
    Install-Asset 'config\opencode.template.json' $tplPath
    $wsEscaped = (Join-Path $mcpDir 'websearch_fallback.py') -replace '\\', '\\'
    (Get-Content $tplPath -Raw) -replace '__WEBSEARCH_SCRIPT__', $wsEscaped | Set-Content $cfgPath -Encoding utf8
    Remove-Item $tplPath -Force
    Write-Host "Wrote $cfgPath" -ForegroundColor Green
} else {
    Write-Host "Keeping existing $cfgPath (pass -Force to overwrite)." -ForegroundColor Yellow
}

# Add ~/.local/bin to User PATH if missing
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$parts = if ($userPath) { $userPath -split ';' } else { @() }
if ($parts -notcontains $binDir) {
    [Environment]::SetEnvironmentVariable('Path', ($userPath.TrimEnd(';') + ';' + $binDir).TrimStart(';'), 'User')
    Write-Host "Added $binDir to User PATH (open a new PowerShell window to use 'qwen')." -ForegroundColor Green
}

# Dependency checks
if (-not (Get-Command opencode.cmd -ErrorAction SilentlyContinue) -and -not (Get-Command opencode -ErrorAction SilentlyContinue)) {
    if (Get-Command npm.cmd -ErrorAction SilentlyContinue) {
        Write-Host "Installing opencode-ai via npm..." -ForegroundColor Cyan
        & npm.cmd install -g opencode-ai
    } else {
        Write-Host "Missing: opencode-ai (install Node.js, then run: npm.cmd install -g opencode-ai)" -ForegroundColor Yellow
    }
}
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
    Write-Host "Missing: uv (needed for MCP tools). Install: irm https://astral.sh/uv/install.ps1 | iex" -ForegroundColor Yellow
}
if (-not (Get-Command llama-server.exe -ErrorAction SilentlyContinue) -and -not (Test-Path 'C:\llama.cpp\llama-server.exe')) {
    Write-Host "Missing: llama-server.exe. Install llama.cpp (e.g. winget install ggml.llamacpp) or add it to PATH." -ForegroundColor Yellow
}

Write-Host "`nDone! Open a new PowerShell window in a project folder and run: qwen or muse" -ForegroundColor Green
