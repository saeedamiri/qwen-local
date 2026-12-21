@echo off
powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0localai-main.ps1" muse %*
