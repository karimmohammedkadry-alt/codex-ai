$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Invoke-Checked {
    param([Parameter(Mandatory = $true)][string]$Label, [Parameter(Mandatory = $true)][scriptblock]$Command)
    Write-Host ''
    Write-Host "=== $Label ===" -ForegroundColor Cyan
    & $Command
    if ($LASTEXITCODE -ne 0) {
        throw "$Label failed with exit code $LASTEXITCODE"
    }
}

if (-not $env:SUPABASE_URL -or -not $env:SUPABASE_PUBLISHABLE_KEY) {
    throw 'Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in this PowerShell session before running this script. Do not paste secrets into chat.'
}

Invoke-Checked 'Flutter version' { flutter --version }
Invoke-Checked 'Resolve dependencies and refresh pubspec.lock' { flutter pub get }
Invoke-Checked 'Static analysis' { flutter analyze --no-pub }
Invoke-Checked 'Unit and widget tests' { flutter test --no-pub --reporter expanded }
Invoke-Checked 'Build Web release' {
    flutter build web --release --no-pub --dart-define=APP_ENV=production "--dart-define=SUPABASE_URL=$env:SUPABASE_URL" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY"
}
Invoke-Checked 'Build Windows release' {
    flutter build windows --release --no-pub --dart-define=APP_ENV=production "--dart-define=SUPABASE_URL=$env:SUPABASE_URL" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY"
}

Write-Host ''
Write-Host 'All local checks passed.' -ForegroundColor Green
Write-Host 'Review git status and commit pubspec.lock if flutter pub get changed it.'
git status --short
