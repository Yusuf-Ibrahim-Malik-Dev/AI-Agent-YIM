#requires -Version 5.1
<#
    OpenCode Backup Verifier
    ------------------------
    Memeriksa integritas payload terhadap manifest.json dan memastikan tidak ada
    file rahasia yang ikut terbawa.

        powershell -ExecutionPolicy Bypass -File .\verify.ps1
        powershell -ExecutionPolicy Bypass -File .\verify.ps1 -TargetHome $env:USERPROFILE
#>
[CmdletBinding()]
param(
    [string]$TargetHome = ''
)

$ErrorActionPreference = 'Stop'
$ScriptRoot   = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$Payload      = Join-Path $ScriptRoot 'payload'
$ManifestPath = Join-Path $ScriptRoot 'manifest.json'
$exitCode     = 0

function Write-Section([string]$Text) { Write-Host ""; Write-Host "== $Text ==" -ForegroundColor Cyan }
function Write-Ok([string]$Text)      { Write-Host "   [OK] $Text" -ForegroundColor Green }
function Write-Warn2([string]$Text)   { Write-Host "   [!] $Text" -ForegroundColor Yellow }

if (-not (Test-Path -LiteralPath $ManifestPath)) { Write-Host "manifest.json tidak ditemukan." -ForegroundColor Red; exit 1 }
if (-not (Test-Path -LiteralPath $Payload))      { Write-Host "payload tidak ditemukan." -ForegroundColor Red; exit 1 }

$manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
$payloadFull = (Resolve-Path -LiteralPath $Payload).Path.TrimEnd('\', '/')

Write-Section "Manifest"
Write-Host "   Dibuat      : $($manifest.createdAt)"
Write-Host "   Sumber      : $($manifest.sourceMachine)"
Write-Host "   OpenCode    : $($manifest.opencodeVersion)"
Write-Host "   File        : $($manifest.fileCount)  ($([math]::Round($manifest.totalBytes/1KB,1)) KB)"

# Secret check
Write-Section "Pemeriksaan rahasia"
$secretPatterns = @('(^|\\)auth\.json$', '(^|\\)mcp-auth\.json$', '\.db(-shm|-wal)?$', '(^|\\)\.env$', 'id_rsa', '\.pem$', '(^|\\)\.key$', '(^|\\)credentials')
$leaks = @()
Get-ChildItem -LiteralPath $Payload -Recurse -Force -File | ForEach-Object {
    $rel = $_.FullName.Substring($payloadFull.Length).TrimStart('\', '/')
    if ($manifest.includesSessions -and $rel -match '^sessions\\') { return }
    foreach ($pat in $secretPatterns) {
        if ($rel -match $pat) { $leaks += $rel; break }
    }
}
if ($leaks.Count -eq 0) {
    Write-Ok "Tidak ada file rahasia/database di payload"
} else {
    $leaks | ForEach-Object { Write-Warn2 "Mencurigakan: $_" }
    $exitCode = 1
}

# Hash check
Write-Section "Pemeriksaan integritas (SHA256)"
$missing = 0; $bad = 0; $ok = 0
foreach ($entry in $manifest.files) {
    $path = Join-Path $payloadFull ($entry.path -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Warn2 "Hilang : $($entry.path)"
        $missing++
        continue
    }
    $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    if ($hash -ne $entry.sha256) {
        Write-Warn2 "Berubah: $($entry.path)"
        $bad++
    } else {
        $ok++
    }
}

# Extra files not in manifest
$manifestPaths = @{}
foreach ($entry in $manifest.files) { $manifestPaths[($entry.path -replace '/', '\')] = $true }
$extra = 0
Get-ChildItem -LiteralPath $Payload -Recurse -Force -File | ForEach-Object {
    $rel = $_.FullName.Substring($payloadFull.Length).TrimStart('\', '/')
    if (-not $manifestPaths.ContainsKey($rel)) { Write-Warn2 "Ekstra : $rel"; $extra++ }
}

Write-Host ""
Write-Host ("   Cocok: {0}   Hilang: {1}   Berubah: {2}   Ekstra: {3}" -f $ok, $missing, $bad, $extra)
if ($missing -eq 0 -and $bad -eq 0) {
    Write-Ok "Payload utuh dan sesuai manifest"
} else {
    Write-Warn2 "Payload TIDAK sepenuhnya cocok dengan manifest"
    $exitCode = 1
}

# Optional installed check
if ($TargetHome) {
    Write-Section "Pemeriksaan instalasi di $TargetHome"
    $checks = @(
        @{ Path = Join-Path $TargetHome '.config\opencode\opencode.jsonc'; Label = 'config opencode.jsonc' },
        @{ Path = Join-Path $TargetHome '.config\opencode\AGENTS.md';       Label = 'AGENTS.md (gaya AI)' },
        @{ Path = Join-Path $TargetHome '.config\opencode\agent';           Label = 'agents' },
        @{ Path = Join-Path $TargetHome '.config\opencode\command';         Label = 'commands' },
        @{ Path = Join-Path $TargetHome '.config\opencode\plugins';         Label = 'plugins' },
        @{ Path = Join-Path $TargetHome '.opencode\skills';                 Label = 'skills ~/.opencode' },
        @{ Path = Join-Path $TargetHome '.agents\skills';                   Label = 'skills ~/.agents' },
        @{ Path = Join-Path $TargetHome '.local\state\opencode\kv.json';    Label = 'state kv.json' },
        @{ Path = Join-Path $TargetHome '.local\state\opencode\model.json'; Label = 'state model.json' }
    )
    $missingInstall = 0
    foreach ($c in $checks) {
        if (Test-Path -LiteralPath $c.Path) { Write-Ok $c.Label } else { Write-Warn2 "BELUM ADA: $($c.Label)"; $missingInstall++ }
    }
    if ($missingInstall -eq 0) { Write-Ok "Semua komponen terpasang" } else { Write-Warn2 "$missingInstall komponen belum terpasang" }
}

exit $exitCode
