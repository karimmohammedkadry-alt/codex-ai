$ErrorActionPreference = "Stop"

Write-Host "CODEX SYSTEM - GitHub upload" -ForegroundColor Cyan
Write-Host "This script uploads the current folder to the private codex-ai repository."
Write-Host ""

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw "Git is not installed. Install Git for Windows, then run this script again."
}

if (-not (Test-Path "pubspec.yaml")) {
    throw "Run this script from inside the extracted flutter_app folder (the folder containing pubspec.yaml)."
}

if (-not (Test-Path ".git")) {
    git init
}

$remote = git remote get-url origin 2>$null
if ($LASTEXITCODE -ne 0 -or -not $remote) {
    git remote add origin "https://github.com/karimmohammedkadry-alt/codex-ai.git"
} elseif ($remote -ne "https://github.com/karimmohammedkadry-alt/codex-ai.git") {
    throw "A different origin is configured: $remote. Stop to avoid pushing to the wrong repository."
}

git branch -M main
git add -A

$staged = git diff --cached --quiet
if ($LASTEXITCODE -ne 0) {
    git commit -m "Upload CODEX SYSTEM Phase 44 source"
}

git push -u origin main
Write-Host ""
Write-Host "Upload completed. Verify the files on GitHub before creating the Vercel deployment." -ForegroundColor Green
