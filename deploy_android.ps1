param(
    [switch]$LaunchScrcpy = $false,
    [string]$Version = "1.0.0"
)

$ErrorActionPreference = "Stop"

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

# 2. Ensure dist/android directory exists
$apkDir = Join-Path $PSScriptRoot "dist\android"
New-Item -ItemType Directory -Force -Path $apkDir | Out-Null
$apkPath = Join-Path $apkDir "BadmintonMobile.apk"

# 3. Stamp build_version.txt so exported APK enables Android OTA AutoUpdater, then export Debug APK
$verFile = Join-Path $PSScriptRoot "data\build_version.txt"
$origVer = if (Test-Path $verFile) { (Get-Content $verFile -Raw).Trim() } else { "dev" }
try {
    Set-Content -Path $verFile -Value $Version -NoNewline -Encoding UTF8
    Write-Host "[1/3] Dang export APK v$Version bang Godot 4.8..." -ForegroundColor Cyan
    & $godotExe --headless --path $PSScriptRoot --export-debug "Android" $apkPath
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $apkPath)) {
        Write-Error "Export APK that bai (exit=$LASTEXITCODE)."
        exit 1
    }
} finally {
    Set-Content -Path $verFile -Value $origVer -NoNewline -Encoding UTF8
}

# Sync APK into releases/ so the Web Download Portal (/download) serves the latest Android APK immediately!
$releasesDir = Join-Path $PSScriptRoot "releases"
New-Item -ItemType Directory -Force -Path $releasesDir | Out-Null
Copy-Item -Path $apkPath -Destination (Join-Path $releasesDir "BadmintonPro-Android.apk") -Force

# 4. Install onto connected Android device via ADB
Write-Host "[2/3] Dang cai APK len dien thoai qua ADB..." -ForegroundColor Cyan
$devices = adb devices | Select-String "\tdevice$"
if (-not $devices) {
    Write-Error "Khong tim thay dien thoai Android nao o trang thai 'device'. Kiem tra cap USB & quyen Go loi USB."
    exit 1
}
adb install -r $apkPath
if ($LASTEXITCODE -ne 0) {
    Write-Error "adb install that bai."
    exit 1
}

# 5. Launch the game on Android!
Write-Host "[3/3] Dang mo game Badminton Mobile tren dien thoai..." -ForegroundColor Green
adb shell monkey -p com.minh.badmintonmobile -c android.intent.category.LAUNCHER 1 | Out-Null

if ($LaunchScrcpy) {
    Start-Process scrcpy -ArgumentList '--window-title', 'Badminton Mobile', '--stay-awake'
}

Write-Host "HOAN TAT! Game da cai va mo tren dien thoai." -ForegroundColor Green
