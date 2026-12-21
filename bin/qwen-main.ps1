# Preserve the qwen entry point and pass OpenCode arguments through unchanged.
& (Join-Path $PSScriptRoot 'localai-main.ps1') qwen @args
exit $LASTEXITCODE
