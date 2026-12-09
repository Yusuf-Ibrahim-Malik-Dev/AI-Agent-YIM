#requires -Version 5.1
<#
    OpenCode Backup Builder
    -----------------------
    Mengambil setup OpenCode yang sedang aktif di komputer ini dan menuliskannya
    ke folder "payload" di samping script, lalu membuat manifest.json + ZIP.

    Jalankan di komputer sumber:
        powershell -ExecutionPolicy Bypass -File .\backup.ps1
        powershell -ExecutionPolicy Bypass -File .\backup.ps1 -IncludeSessions
        powershell -ExecutionPolicy Bypass -File .\backup.ps1 -NoZip

    Yang TIDAK pernah disertakan (demi keamanan / ukuran):
        auth.json, mcp-auth.json, token/secret, database sesi (kecuali -IncludeSessions),
        cache, log, snapshot, tool-output.
#>
[CmdletBinding()]
param(
    [string]$SourceHome = $env:USERPROFILE,
    [string]$Output = $PSScriptRoot,
    [switch]$IncludeSessions,
    [switch]$NoZip
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($SourceHome)) { $SourceHome = $env:USERPROFILE }
if ([string]::IsNullOrWhiteSpace($Output)) {
    $Output = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
}
$Stamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
$Payload = Join-Path $Output 'payload'
$script:copyErrors = 0

function Write-Section([string]$Text) { Write-Host ""; Write-Host "== $Text ==" -ForegroundColor Cyan }
function Write-Info([string]$Text)    { Write-Host "   $Text" }
function Write-Ok([string]$Text)      { Write-Host "   [OK] $Text" -ForegroundColor Green }
function Write-Warn2([string]$Text)   { Write-Host "   [!] $Text" -ForegroundColor Yellow }

function Copy-Tree {
    param(
        [string]$Source,
        [string]$Dest,
        [string[]]$ExcludePatterns = @(),
        [string]$Label
    )
    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Warn2 "Lewati (tidak ada): $Source"
        $script:copyErrors++
        return
    }
    $srcFull = (Resolve-Path -LiteralPath $Source).Path.TrimEnd('\', '/')
    $files = @()
    try {
        $files = Get-ChildItem -LiteralPath $srcFull -Recurse -Force -File -ErrorAction Stop
    } catch {
        Write-Warn2 "Enumerasi gagal di ${Label}: $($_.Exception.Message)"
        $script:copyErrors++
    }
    $copied = 0
    foreach ($file in $files) {
        $rel = $file.FullName.Substring($srcFull.Length).TrimStart('\', '/')
        $skip = $false
        foreach ($pat in $ExcludePatterns) {
            if ($rel -match $pat) { $skip = $true; break }
        }
        if ($skip) { continue }
        $target = Join-Path $Dest $rel
        $targetDir = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $targetDir)) {
            New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
        }
        try {
            Copy-Item -LiteralPath $file.FullName -Destination $target -Force
            $copied++
        } catch {
            Write-Warn2 "Gagal menyalin ${rel}: $($_.Exception.Message)"
            $script:copyErrors++
        }
    }
    Write-Ok ("{0}: {1} file" -f $Label, $copied)
}

function Get-GlobalNpmVersions {
    $fallback = [ordered]@{
        '@opencode/cli'            = '2.4.6'
        '@colbymchenry/codegraph'  = '1.6.4'
        'rea-agents'               = '6.7.0'
        'ui-ux-pro-max-cli'        = '2.15.0'
    }
    $opencodeNames = @('@opencode/cli', 'opencode-ai')
    $companions = @('@colbymchenry/codegraph', 'rea-agents', 'ui-ux-pro-max-cli')
    try {
        $oldEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $raw = (& npm ls -g --json 2>$null | Out-String)
        $exit = $LASTEXITCODE
        $ErrorActionPreference = $oldEap
        if ([string]::IsNullOrWhiteSpace($raw)) { throw "npm ls tidak menghasilkan output (exit $exit)." }
        $obj = $raw | ConvertFrom-Json
        $deps = $obj.dependencies
        $result = [ordered]@{}

        # OpenCode v2 memakai paket @opencode/cli; v1 memakai opencode-ai.
        $ocName = $opencodeNames | Where-Object { $deps -and $deps.PSObject.Properties.Name -contains $_ } | Select-Object -First 1
        if ($ocName) {
            $ver = $deps.$ocName.version
            if (-not [string]::IsNullOrWhiteSpace($ver)) { $result[$ocName] = $ver }
        }
        if ($result.Count -eq 0) {
            $cliVersion = ((Get-OpencodeVersion) -replace '^opencode\s+v?', '').Trim()
            if ([string]::IsNullOrWhiteSpace($cliVersion) -or $cliVersion -eq 'unknown') {
                $cliVersion = $fallback['@opencode/cli']
            }
            $result['@opencode/cli'] = $cliVersion
        }

        foreach ($name in $companions) {
            $ver = $null
            if ($deps -and $deps.PSObject.Properties.Name -contains $name) { $ver = $deps.$name.version }
            if ([string]::IsNullOrWhiteSpace($ver)) { $ver = $fallback[$name] }
            $result[$name] = $ver
        }
        return $result
    } catch {
        Write-Warn2 "Gagal membaca versi npm global, memakai versi default."
        return $fallback
    }
}

function Get-OpencodeVersion {
    $ver = ''
    if (Get-Command opencode -ErrorAction SilentlyContinue) {
        $oldEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try { $ver = (& opencode --version 2>$null | Select-Object -First 1) } catch { $ver = '' }
        $ErrorActionPreference = $oldEap
    }
    if ([string]::IsNullOrWhiteSpace($ver)) { $ver = 'unknown' }
    return $ver
}

Write-Section "OpenCode Backup Builder"
Write-Info "Source home : $SourceHome"
Write-Info "Output      : $Output"

if (-not (Test-Path -LiteralPath $SourceHome)) { throw "SourceHome tidak ditemukan: $SourceHome" }
if (-not (Test-Path -LiteralPath $Output)) { New-Item -ItemType Directory -Path $Output -Force | Out-Null }

if (Test-Path -LiteralPath $Payload) {
    Write-Info "Membersihkan payload lama..."
    Remove-Item -LiteralPath $Payload -Recurse -Force
}
New-Item -ItemType Directory -Path $Payload -Force | Out-Null

# ---------------------------------------------------------------------------
# Copy payload
# ---------------------------------------------------------------------------
Write-Section "Mengambil konfigurasi"
$configExclude = @(
    '(^|\\)node_modules\\',
    '\.bak',
    '\.rea\.backup',
    '(^|\\)auth\.json$',
    '(^|\\)mcp-auth\.json$',
    '\.db$', '\.db-shm$', '\.db-wal$',
    '(^|\\)log\\', '(^|\\)snapshot\\', '(^|\\)tool-output\\', '(^|\\)repos\\',
    '(^|\\)\.git\\',
    '(^|\\)\.env$', '\.pem$', 'id_rsa', '(^|\\)\.key$', '(^|\\)credentials'
)
Copy-Tree -Source (Join-Path $SourceHome '.config\opencode') -Dest (Join-Path $Payload 'config') -ExcludePatterns $configExclude -Label 'OpenCode config'

$skillExclude = @(
    '(^|\\)node_modules\\', '__pycache__', '(^|\\)\.git\\', '\.pyc$',
    '(^|\\)\.env$', '\.pem$', 'id_rsa', '(^|\\)\.key$', '(^|\\)credentials'
)
Copy-Tree -Source (Join-Path $SourceHome '.opencode\skills') -Dest (Join-Path $Payload 'opencode\skills') -ExcludePatterns $skillExclude -Label 'Skills ~/.opencode'
Copy-Tree -Source (Join-Path $SourceHome '.agents\skills')  -Dest (Join-Path $Payload 'agents\skills')  -ExcludePatterns $skillExclude -Label 'Skills ~/.agents'

# package.json untuk dependency plugin
$ocPkg = Join-Path $SourceHome '.opencode\package.json'
if (Test-Path -LiteralPath $ocPkg) {
    $ocDest = Join-Path $Payload 'opencode\package.json'
    New-Item -ItemType Directory -Path (Split-Path -Parent $ocDest) -Force | Out-Null
    Copy-Item -LiteralPath $ocPkg -Destination $ocDest -Force
    $ocLock = Join-Path $SourceHome '.opencode\package-lock.json'
    if (Test-Path -LiteralPath $ocLock) { Copy-Item -LiteralPath $ocLock -Destination (Join-Path $Payload 'opencode\package-lock.json') -Force }
    Write-Ok "Package ~/.opencode: package.json (+lock bila ada)"
}

# State UI / preferensi model
$stateDest = Join-Path $Payload 'state'
New-Item -ItemType Directory -Path $stateDest -Force | Out-Null
foreach ($name in @('kv.json', 'model.json')) {
    $src = Join-Path $SourceHome ".local\state\opencode\$name"
    if (Test-Path -LiteralPath $src) {
        Copy-Item -LiteralPath $src -Destination (Join-Path $stateDest $name) -Force
        Write-Ok "State $name"
    }
}

# .editorconfig global (baseline formatting)
$ec = Join-Path $SourceHome '.editorconfig'
if (Test-Path -LiteralPath $ec) {
    Copy-Item -LiteralPath $ec -Destination (Join-Path $Payload 'editorconfig') -Force
    Write-Ok ".editorconfig global"
}

# Sesi/riwayat chat (opsional)
if ($IncludeSessions) {
    Write-Section "Mengambil sesi/riwayat chat"
    $dataDir  = Join-Path $SourceHome '.local\share\opencode'
    $sessDest = Join-Path $Payload 'sessions'
    New-Item -ItemType Directory -Path $sessDest -Force | Out-Null
    $srcDb = Join-Path $dataDir 'opencode.db'

    function Copy-RawSessions {
        foreach ($name in @('opencode.db', 'opencode.db-shm', 'opencode.db-wal')) {
            $src = Join-Path $dataDir $name
            if (-not (Test-Path -LiteralPath $src)) { continue }
            $dst = Join-Path $sessDest $name
            try {
                $in  = [System.IO.File]::Open($src, 'Open', 'Read', 'ReadWrite')
                $out = [System.IO.File]::Create($dst)
                try { $in.CopyTo($out) } finally { $out.Dispose(); $in.Dispose() }
                Write-Ok "Sesi (mentah) $name"
            } catch {
                Write-Warn2 "Gagal menyalin ${name}: $($_.Exception.Message)"
                $script:copyErrors++
            }
        }
    }

    if (Test-Path -LiteralPath $srcDb) {
        if (Get-Command node -ErrorAction SilentlyContinue) {
            $snap   = Join-Path $sessDest 'opencode.db'
            $helper = Join-Path $env:TEMP ("oc_snapshot_{0}.cjs" -f $Stamp)
            $code = @'
const { DatabaseSync } = require('node:sqlite');
const [src, dst] = process.argv.slice(2);
const db = new DatabaseSync(src, { readOnly: true });
db.exec(`VACUUM INTO '${dst.replace(/'/g, "''")}'`);
db.close();
'@
            Set-Content -LiteralPath $helper -Value $code -Encoding UTF8
            $oldEap = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            & node $helper $srcDb $snap 2>&1 | Out-Null
            $snapExit = $LASTEXITCODE
            $ErrorActionPreference = $oldEap
            Remove-Item -LiteralPath $helper -Force -ErrorAction SilentlyContinue
            if ($snapExit -eq 0 -and (Test-Path -LiteralPath $snap) -and ((Get-Item -LiteralPath $snap).Length -gt 0)) {
                Write-Ok "Sesi (snapshot konsisten via VACUUM INTO) opencode.db"
            } else {
                Write-Warn2 "Snapshot konsisten gagal; menyalin file mentah. Tutup OpenCode agar aman."
                Copy-RawSessions
            }
        } else {
            Write-Warn2 "Node.js tidak ada; menyalin file sesi mentah. Tutup OpenCode agar aman."
            Copy-RawSessions
        }
    } else {
        Write-Warn2 "opencode.db tidak ditemukan; tidak ada sesi untuk dibackup."
    }
}

# ---------------------------------------------------------------------------
# Manifest
# ---------------------------------------------------------------------------
Write-Section "Membuat manifest"
$npmVersions = Get-GlobalNpmVersions

$fileEntries = @()
Get-ChildItem -LiteralPath $Payload -Recurse -Force -File | ForEach-Object {
    $rel = $_.FullName.Substring((Resolve-Path -LiteralPath $Payload).Path.Length).TrimStart('\', '/')
    $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    $fileEntries += [ordered]@{
        path   = ($rel -replace '\\', '/')
        size   = $_.Length
        sha256 = $hash
    }
}

$skillNames = @()
$skillRoot = Join-Path $Payload 'opencode\skills'
if (Test-Path -LiteralPath $skillRoot) {
    $skillNames += Get-ChildItem -LiteralPath $skillRoot -Directory | Select-Object -ExpandProperty Name
}
$agentSkillRoot = Join-Path $Payload 'agents\skills'
if (Test-Path -LiteralPath $agentSkillRoot) {
    $skillNames += (Get-ChildItem -LiteralPath $agentSkillRoot -Directory | ForEach-Object { "(agents) $($_.Name)" })
}

$manifest = [ordered]@{
    schemaVersion = 1
    product       = 'opencode-portable-backup'
    createdAt     = (Get-Date).ToString('o')
    sourceMachine = ("{0} / {1}" -f $env:COMPUTERNAME, $env:USERNAME)
    sourceHome    = $SourceHome
    opencodeVersion = (Get-OpencodeVersion)
    npmGlobal     = $npmVersions
    skills        = $skillNames
    includesSessions = [bool]$IncludeSessions
    excluded      = @('auth.json', 'mcp-auth.json', 'tokens/secrets', 'cache', 'log', 'snapshot', 'tool-output')
    fileCount     = $fileEntries.Count
    totalBytes    = (($fileEntries | ForEach-Object { [int64]$_.size } | Measure-Object -Sum).Sum)
    files         = $fileEntries
}

$manifestPath = Join-Path $Output 'manifest.json'
$manifestJson = $manifest | ConvertTo-Json -Depth 8
[System.IO.File]::WriteAllText($manifestPath, $manifestJson, (New-Object System.Text.UTF8Encoding($false)))
Write-Ok ("manifest.json  ({0} file, {1:N0} bytes)" -f $manifest.fileCount, $manifest.totalBytes)

# ---------------------------------------------------------------------------
# ZIP
# ---------------------------------------------------------------------------
if (-not $NoZip) {
    Write-Section "Membuat ZIP"
    $zipDir = Split-Path -Parent $Output
    if ([string]::IsNullOrWhiteSpace($zipDir)) { $zipDir = $Output }
    $zipPath = Join-Path $zipDir ("opencode-backup-{0}.zip" -f $Stamp)
    if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
    $items = Get-ChildItem -LiteralPath $Output -Force | Where-Object { $_.Name -ne '.git' }
    Compress-Archive -Path ($items | Select-Object -ExpandProperty FullName) -DestinationPath $zipPath -CompressionLevel Optimal -Force
    $zipMb = [math]::Round((Get-Item -LiteralPath $zipPath).Length / 1MB, 2)
    Write-Ok ("ZIP -> {0}  ({1} MB)" -f $zipPath, $zipMb)
}

if ($script:copyErrors -gt 0) {
    Write-Section "Selesai dengan peringatan"
    Write-Host ("   {0} file/direktori gagal disalin. Backup mungkin TIDAK lengkap." -f $script:copyErrors) -ForegroundColor Yellow
    Write-Host "   Periksa pesan [!] di atas, lalu jalankan ulang backup.ps1." -ForegroundColor Yellow
    exit 1
}

Write-Section "Selesai"
Write-Host "Backup siap. Salin seluruh folder ini (atau file ZIP) ke komputer baru,"
Write-Host "lalu jalankan:  powershell -ExecutionPolicy Bypass -File .\install.ps1"
