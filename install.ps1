#requires -Version 5.1
<#
    OpenCode Portable Installer
    ---------------------------
    Memulihkan setup OpenCode lengkap dari folder "payload" di samping script ini:
    config, provider/model, MCP, agents, skills, plugins, commands, workflow,
    token-optimization, theme, dan state UI.

    Jalankan dari folder ini:
        powershell -ExecutionPolicy Bypass -File .\install.ps1

    Opsi:
        -TargetHome <path>   Folder home tujuan (default: %USERPROFILE%).
        -SkipGlobalNpm       Jangan install paket global npm.
        -SkipNpmInstall      Jangan npm install dependency plugin.
        -InstallPrereqs      Coba install Node.js LTS otomatis via winget.
        -NoBackup            Timpa tanpa membuat backup folder lama.
#>
[CmdletBinding()]
param(
    [string]$TargetHome = $env:USERPROFILE,
    [switch]$SkipGlobalNpm,
    [switch]$SkipNpmInstall,
    [switch]$InstallPrereqs,
    [switch]$NoBackup,
    [switch]$SkipVerify
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($TargetHome)) { $TargetHome = $env:USERPROFILE }
$ScriptRoot   = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$Payload      = Join-Path $ScriptRoot 'payload'
$ManifestPath = Join-Path $ScriptRoot 'manifest.json'
$Stamp        = Get-Date -Format 'yyyyMMdd-HHmmss'
$script:failed = $false

function Set-Failed([string]$Text) { Write-Warn2 $Text; $script:failed = $true }

function Write-Section([string]$Text) { Write-Host ""; Write-Host "== $Text ==" -ForegroundColor Cyan }
function Write-Info([string]$Text)    { Write-Host "   $Text" }
function Write-Ok([string]$Text)      { Write-Host "   [OK] $Text" -ForegroundColor Green }
function Write-Warn2([string]$Text)   { Write-Host "   [!] $Text" -ForegroundColor Yellow }
function Fail([string]$Text)          { Write-Host "   [X] $Text" -ForegroundColor Red; exit 1 }

function Get-BackupPath([string]$Path) {
    $parent = Split-Path -Parent $Path
    $leaf   = Split-Path -Leaf $Path
    return (Join-Path $parent ("{0}.opencode-bak-{1}" -f $leaf, $Stamp))
}

function Backup-IfExists([string]$Path, [string]$Label) {
    if (Test-Path -LiteralPath $Path) {
        if ($NoBackup) {
            Remove-Item -LiteralPath $Path -Recurse -Force
        } else {
            $bak = Get-BackupPath $Path
            Move-Item -LiteralPath $Path -Destination $bak
            Write-Info "Backup $Label lama -> $bak"
        }
    }
}

function Restore-Directory([string]$Source, [string]$Dest, [string]$Label) {
    if (-not (Test-Path -LiteralPath $Source)) { Set-Failed "Payload tidak ada: $Source"; return }
    Backup-IfExists $Dest $Label
    $parent = Split-Path -Parent $Dest
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    Copy-Item -LiteralPath $Source -Destination $Dest -Recurse -Force
    Write-Ok "$Label -> $Dest"
}

function Merge-Directory([string]$Source, [string]$Dest, [string]$Label) {
    if (-not (Test-Path -LiteralPath $Source)) { Set-Failed "Payload tidak ada: $Source"; return }
    if (-not (Test-Path -LiteralPath $Dest)) { New-Item -ItemType Directory -Path $Dest -Force | Out-Null }
    Get-ChildItem -LiteralPath $Source -Force | ForEach-Object {
        $target = Join-Path $Dest $_.Name
        if (Test-Path -LiteralPath $target) { Backup-IfExists $target ("{0}/{1}" -f $Label, $_.Name) }
        Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force
    }
    Write-Ok "$Label -> $Dest"
}

function Restore-File([string]$Source, [string]$Dest, [string]$Label) {
    if (-not (Test-Path -LiteralPath $Source)) { Set-Failed "Payload tidak ada: $Source"; return }
    $parent = Split-Path -Parent $Dest
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    Backup-IfExists $Dest $Label
    Copy-Item -LiteralPath $Source -Destination $Dest -Force
    Write-Ok "$Label -> $Dest"
}

function Test-PayloadIntegrity {
    if (-not $manifest) { Write-Warn2 "manifest.json tidak ada; verifikasi integritas dilewati."; return }
    $bad = 0
    foreach ($entry in $manifest.files) {
        $p = Join-Path $Payload ($entry.path -replace '/', '\')
        if (-not (Test-Path -LiteralPath $p)) { $bad++; continue }
        if ((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne $entry.sha256) { $bad++ }
    }
    if ($bad -gt 0) { Fail "Payload rusak / tidak cocok manifest ($bad file). Jalankan verify.ps1 lalu buat backup ulang." }
    Write-Ok "Integritas payload cocok dengan manifest"
}

# ---------------------------------------------------------------------------
# Validasi paket
# ---------------------------------------------------------------------------
if (-not (Test-Path -LiteralPath $Payload)) {
    Fail "Folder payload tidak ditemukan: $Payload. Pastikan script dijalankan dari folder backup."
}

$manifest = $null
if (Test-Path -LiteralPath $ManifestPath) {
    try { $manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json } catch { $manifest = $null }
}

Write-Section "OpenCode Portable Installer"
Write-Info "Target home : $TargetHome"
if ($manifest) {
    $ocLabel = 'unknown'
    if ($manifest.npmGlobal) {
        $names = $manifest.npmGlobal.PSObject.Properties.Name
        foreach ($name in @('@opencode/cli', 'opencode-ai')) {
            if ($names -contains $name) { $ocLabel = "$name@$($manifest.npmGlobal.$name)"; break }
        }
    }
    Write-Info "Sumber      : $($manifest.sourceMachine)  ($($manifest.createdAt))"
    Write-Info "OpenCode    : $ocLabel"
}

$TargetHome = [System.IO.Path]::GetFullPath($TargetHome)
if (-not (Test-Path -LiteralPath $TargetHome)) { Fail "Target home tidak ditemukan: $TargetHome" }

if (-not $SkipVerify) {
    Write-Section "Verifikasi integritas payload"
    Test-PayloadIntegrity
} else {
    Write-Warn2 "Verifikasi integritas payload dilewati (-SkipVerify)"
}

# ---------------------------------------------------------------------------
# Prasyarat: Node.js / npm
# ---------------------------------------------------------------------------
Write-Section "Prasyarat"
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
    if ($InstallPrereqs -and (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Warn2 "Node.js belum ada. Install Node.js LTS via winget..."
        & winget install --id OpenJS.NodeJS.LTS -e --silent --accept-source-agreements --accept-package-agreements
        $machinePath = [System.Environment]::GetEnvironmentVariable('Path', 'Machine')
        $userPath    = [System.Environment]::GetEnvironmentVariable('Path', 'User')
        $env:Path    = $machinePath + ';' + $userPath + ';' + $env:Path
        $node = Get-Command node -ErrorAction SilentlyContinue
    }
    if (-not $node) {
        Fail "Node.js tidak ditemukan. Install Node.js LTS dari https://nodejs.org lalu jalankan ulang, atau: .\install.ps1 -InstallPrereqs"
    }
}
Write-Ok "Node.js $((& node -v))"

$npm = Get-Command npm -ErrorAction SilentlyContinue
if (-not $npm) { Fail "npm tidak ditemukan. Install Node.js LTS terlebih dahulu." }

# ---------------------------------------------------------------------------
# Paket global npm (opencode + MCP/skill CLI)
# ---------------------------------------------------------------------------
if (-not $SkipGlobalNpm) {
    Write-Section "Install paket global npm"
    $pkgs = @()
    if ($manifest -and $manifest.npmGlobal) {
        foreach ($p in $manifest.npmGlobal.PSObject.Properties) {
            $pkgs += ("{0}@{1}" -f $p.Name, $p.Value)
        }
    } else {
        $pkgs = @('opencode-ai@latest')
    }
    Write-Info ($pkgs -join ', ')
    & npm install -g $pkgs
    if ($LASTEXITCODE -ne 0) { Fail "npm install -g gagal (exit $LASTEXITCODE)." }
    Write-Ok "Paket global terpasang"

    $installedRaw = ''
    if (Get-Command opencode -ErrorAction SilentlyContinue) {
        $oldEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try { $installedRaw = (& opencode --version 2>$null | Select-Object -First 1) } catch { $installedRaw = '' }
        $ErrorActionPreference = $oldEap
    }
    if ($installedRaw) {
        Write-Ok "Versi terpasang: $installedRaw"
        $expected = ''
        if ($manifest -and $manifest.opencodeVersion) {
            $expected = ($manifest.opencodeVersion -replace '^opencode\s+v?', '').Trim()
        }
        $actual = ($installedRaw -replace '^opencode\s+v?', '').Trim()
        if ($expected -and $expected -ne 'unknown' -and $actual -ne $expected) {
            Write-Warn2 "Versi OpenCode terpasang ($installedRaw) beda dari backup ($($manifest.opencodeVersion)). Jalankan 'opencode upgrade' bila perlu."
        }
    }
} else {
    Write-Warn2 "Lewati install paket global npm (-SkipGlobalNpm)"
}

# ---------------------------------------------------------------------------
# Restore konfigurasi
# ---------------------------------------------------------------------------
Write-Section "Restore konfigurasi"

Restore-Directory (Join-Path $Payload 'config') (Join-Path $TargetHome '.config\opencode') 'OpenCode config'

$ocSkillsSrc = Join-Path $Payload 'opencode\skills'
$ocSkillsDst = Join-Path $TargetHome '.opencode\skills'
Merge-Directory $ocSkillsSrc $ocSkillsDst 'Skills global (~/.opencode/skills)'

Restore-File (Join-Path $Payload 'opencode\package.json') (Join-Path $TargetHome '.opencode\package.json') 'Package ~/.opencode'

$agentsSrc = Join-Path $Payload 'agents\skills'
$agentsDst = Join-Path $TargetHome '.agents\skills'
Merge-Directory $agentsSrc $agentsDst 'Skills agents (~/.agents/skills)'

$stateSrc = Join-Path $Payload 'state'
$stateDst = Join-Path $TargetHome '.local\state\opencode'
foreach ($name in @('kv.json', 'model.json')) {
    $src = Join-Path $stateSrc $name
    if (Test-Path -LiteralPath $src) {
        Restore-File $src (Join-Path $stateDst $name) "State $name"
    }
}

# Opsional: sesi/riwayat chat bila ikut dibackup
$sessionsSrc = Join-Path $Payload 'sessions'
if (Test-Path -LiteralPath $sessionsSrc) {
    $sessionsDst = Join-Path $TargetHome '.local\share\opencode'
    if (-not (Test-Path -LiteralPath $sessionsDst)) { New-Item -ItemType Directory -Path $sessionsDst -Force | Out-Null }
    $targetDb = Join-Path $sessionsDst 'opencode.db'
    if (Test-Path -LiteralPath $targetDb) { Backup-IfExists $targetDb 'Sesi opencode.db' }
    foreach ($stale in @('opencode.db-shm', 'opencode.db-wal')) {
        $stalePath = Join-Path $sessionsDst $stale
        if ((Test-Path -LiteralPath $stalePath) -and -not (Test-Path -LiteralPath (Join-Path $sessionsSrc $stale))) {
            Remove-Item -LiteralPath $stalePath -Force
        }
    }
    Copy-Item -Path (Join-Path $sessionsSrc '*') -Destination $sessionsDst -Recurse -Force
    Write-Ok "Sesi/riwayat chat -> $sessionsDst"
}

$editorconfigSrc = Join-Path $Payload 'editorconfig'
if (Test-Path -LiteralPath $editorconfigSrc) {
    Restore-File $editorconfigSrc (Join-Path $TargetHome '.editorconfig') '.editorconfig global'
}

# ---------------------------------------------------------------------------
# Dependency plugin (@opencode-ai/plugin) via npm install
# ---------------------------------------------------------------------------
if (-not $SkipNpmInstall) {
    Write-Section "Install dependency plugin"
    $dirs = @((Join-Path $TargetHome '.config\opencode'), (Join-Path $TargetHome '.opencode'))
    foreach ($dir in $dirs) {
        if (Test-Path -LiteralPath (Join-Path $dir 'package.json')) {
            Write-Info "npm install  ($dir)"
            Push-Location -LiteralPath $dir
            try {
                & npm install --no-audit --no-fund
                if ($LASTEXITCODE -ne 0) { Set-Failed "npm install gagal di $dir." }
                else { Write-Ok "Dependency siap di $dir" }
            } finally {
                Pop-Location
            }
        }
    }
} else {
    Write-Warn2 "Lewati npm install dependency plugin (-SkipNpmInstall)"
}

# ---------------------------------------------------------------------------
# Ringkasan
# ---------------------------------------------------------------------------
Write-Section "Selesai"
if ($script:failed) {
    Write-Host "Instalasi TIDAK lengkap: ada langkah yang gagal (lihat pesan [!] di atas)." -ForegroundColor Red
    exit 1
}
Write-Host "Setup OpenCode berhasil dipulihkan ke:" -ForegroundColor Green
Write-Host "  $TargetHome\.config\opencode" -ForegroundColor Green
Write-Host "  $TargetHome\.opencode\skills" -ForegroundColor Green
Write-Host "  $TargetHome\.agents\skills" -ForegroundColor Green
Write-Host ""
Write-Host "Langkah berikutnya:" -ForegroundColor Yellow
Write-Host "  1. Tutup terminal lama, buka terminal BARU (agar PATH npm ter-refresh)."
Write-Host "  2. Jalankan:  opencode --version    (harus menampilkan versi yang sama)"
Write-Host "  3. Jalankan:  opencode"
Write-Host ""
Write-Host "Kredensial/login TIDAK ikut dibackup demi keamanan:" -ForegroundColor Yellow
Write-Host "  - Provider opencode/openrouter : jalankan 'opencode auth login' bila perlu."
Write-Host "  - MCP graphify                 : jalankan 'opencode mcp auth graphify' (opsional, default nonaktif)."
Write-Host ""
Write-Host "Model, provider, MCP, agents, skills, plugins, commands, workflow,"
Write-Host "dan token-optimization sudah ikut dan tidak perlu dikonfigurasi ulang."
