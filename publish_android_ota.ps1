param(
    [string]$Version = ""
)

$ErrorActionPreference = "Stop"

if (-not $Version) {
    $Version = "1.0." + (Get-Date -Format "yyyyMMddHHmm")
}

# 1. Locate Godot 4.8 console executable
$godotExe = $env:GODOT_BIN
if (-not $godotExe -or -not (Test-Path $godotExe)) {
    $pkg = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine*" -Recurse -Filter "*console*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pkg) { $godotExe = $pkg.FullName }
}
if (-not $godotExe -or -not (Test-Path $godotExe)) {
    $cmd = Get-Command godot_console, godot -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $godotExe = $cmd.Source }
}
if (-not $godotExe -or -not (Test-Path $godotExe)) {
    Write-Error "Khong tim thay Godot 4.8. Hay cai bang: winget install GodotEngine.GodotEngine"
    exit 1
}

$releasesDir = Join-Path $PSScriptRoot "releases"
$distAndroid = Join-Path $PSScriptRoot "dist\android"
New-Item -ItemType Directory -Force -Path $releasesDir | Out-Null
New-Item -ItemType Directory -Force -Path $distAndroid | Out-Null

$verFile = Join-Path $PSScriptRoot "data\build_version.txt"
$origVer = if (Test-Path $verFile) { (Get-Content $verFile -Raw).Trim() } else { "dev" }

$pckOut = Join-Path $releasesDir "BadmintonPro-Android.pck"
$verJsonPath = Join-Path $releasesDir "version.json"

try {
    # Stamp build_version.txt inside the exported .pck
    Set-Content -Path $verFile -Value $Version -NoNewline -Encoding UTF8

    Write-Host "[1/2] Dang export goi OTA Android (.pck) phien ban v$Version..." -ForegroundColor Cyan
    & $godotExe --headless --path $PSScriptRoot --export-pack "Android" $pckOut
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $pckOut)) {
        Write-Error "Export Android .pck that bai (exit=$LASTEXITCODE)."
        exit 1
    }
    Copy-Item -Path $pckOut -Destination (Join-Path $distAndroid "BadmintonPro-Android.pck") -Force
} finally {
    # Always restore data/build_version.txt so git working tree stays clean
    Set-Content -Path $verFile -Value $origVer -NoNewline -Encoding UTF8
}

Write-Host "[2/2] Dang tinh SHA-256 va cap nhat releases/version.json..." -ForegroundColor Cyan
$sha = (Get-FileHash -Path $pckOut -Algorithm SHA256).Hash.ToLower()
$sizeBytes = (Get-Item $pckOut).Length

$meta = @{}
if (Test-Path $verJsonPath) {
    try {
        $existing = Get-Content $verJsonPath -Raw | ConvertFrom-Json
        foreach ($prop in $existing.PSObject.Properties) {
            $meta[$prop.Name] = $prop.Value
        }
    } catch {}
}

$meta["available"] = $true
if (-not $meta.ContainsKey("version") -or -not $meta["version"]) {
    $meta["version"] = $Version
}
$meta["android_pck_version"] = $Version
$meta["android_pck_url"] = "/download/BadmintonPro-Android.pck"
$meta["android_pck_sha256"] = $sha
$meta["android_pck_size"] = $sizeBytes
$meta["android_min_engine"] = "4.8"
$meta["updated_at"] = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

$jsonText = $meta | ConvertTo-Json -Depth 4
[System.IO.File]::WriteAllText($verJsonPath, $jsonText, (New-Object System.Text.UTF8Encoding($false)))

$mb = [math]::Round($sizeBytes / 1MB, 2)
Write-Host ""
Write-Host "HOAN TAT! Goi OTA Android v$Version da san sang:" -ForegroundColor Green
Write-Host "  - File patch : $pckOut ($mb MB)" -ForegroundColor White
Write-Host "  - Manifest   : $verJsonPath" -ForegroundColor White
Write-Host "  - SHA-256    : $sha" -ForegroundColor DarkGray
Write-Host ""
Write-Host "Upload 2 file (BadmintonPro-Android.pck + version.json) len GitHub Release -> tat ca may Android se tu update khi mo game!" -ForegroundColor Yellow
