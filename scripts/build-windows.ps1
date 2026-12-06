# Builds the Windows desktop application and Go core for Amirvpn into dist\:
#   - dist\Amirvpn-<version>\                  (runnable portable directory)
#   - dist\Amirvpn-<version>-Windows-x64.zip   (portable archive)
#   - dist\Amirvpn-<version>-Windows-Setup-x64.exe (Inno Setup installer, if app\windows\installer\amirvpn.iss exists)
#
# Version is read from app\pubspec.yaml unless -AppVersion is passed.
#Requires -Version 7
param([string]$AppVersion)
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$module = 'github.com/amirvpn/amirvpn/core'
$pubspec = Join-Path $root 'app\pubspec.yaml'
if (-not (Test-Path $pubspec)) { throw "Missing $pubspec" }

$match = Select-String -Path $pubspec -Pattern '^version:\s*(\d+\.\d+\.\d+)'
if (-not $match) { throw 'Could not parse version (major.minor.patch) from app\pubspec.yaml' }
$version = if ($AppVersion) { $AppVersion } else { $match.Matches[0].Groups[1].Value }

$distDir = Join-Path $root 'dist'
$out = Join-Path $distDir "Amirvpn-$version"
if (Test-Path $out) { Remove-Item -LiteralPath $out -Recurse -Force }

# 1. Build Flutter Windows release app
Push-Location (Join-Path $root 'app')
try {
    foreach ($stale in 'build\flutter_assets', 'build\windows\x64\runner\Release\data\flutter_assets') {
        if (Test-Path $stale) { Remove-Item -LiteralPath $stale -Recurse -Force }
    }
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
    flutter build windows --release --no-pub "--dart-define=APP_VERSION=$version"
    if ($LASTEXITCODE -ne 0) { throw 'flutter build windows failed' }
} finally {
    Pop-Location
}

New-Item -ItemType Directory -Force $distDir | Out-Null
$flutterRelease = Join-Path $root 'app\build\windows\x64\runner\Release'
if (-not (Test-Path $flutterRelease)) { throw "Flutter Windows release output not found at $flutterRelease" }
Copy-Item $flutterRelease $out -Recurse

# 2. Build Go core (amirvpn-core.exe) and TUN service (amirvpn-tun.exe)
$public = & "$PSScriptRoot\signing-key.ps1"
$coreOut = Join-Path $out 'core'
New-Item -ItemType Directory -Force $coreOut | Out-Null

Push-Location (Join-Path $root 'core')
try {
    $env:APP_VERSION = $version
    go generate ./cmd/amirvpn-core
    if ($LASTEXITCODE -ne 0) { throw 'go generate failed for amirvpn-core' }

    $ldflags = "-s -w -X $module/internal/version.Current=$version"
    if ($public) { $ldflags += " -X $module/internal/signing.Key=$public" }

    $env:CGO_ENABLED = '0'
    go build -trimpath -ldflags $ldflags -o (Join-Path $coreOut 'amirvpn-core.exe') ./cmd/amirvpn-core
    if ($LASTEXITCODE -ne 0) { throw 'go build failed for amirvpn-core' }

    & "$PSScriptRoot\build-windows-tun.ps1" -Version $version -Out $coreOut -PublicKey $public
} finally {
    Remove-Item Env:APP_VERSION -ErrorAction SilentlyContinue
    Remove-Item Env:CGO_ENABLED -ErrorAction SilentlyContinue
    Pop-Location
}

# 3. Package clean portable ZIP and optional Inno Setup installer (.exe)
$stage = Join-Path $distDir ".stage-$version"
$appStage = Join-Path $stage 'Amirvpn'
Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $appStage | Out-Null

Get-ChildItem $out -Force |
    Where-Object { $_.Name -notin 'user-data', 'portable' } |
    Copy-Item -Destination $appStage -Recurse

$zip = Join-Path $distDir "Amirvpn-$version-Windows-x64.zip"
$installerExe = Join-Path $distDir "Amirvpn-$version-Windows-Setup-x64.exe"
$issFile = Join-Path $root 'app\windows\installer\amirvpn.iss'

try {
    Compress-Archive -Path $appStage -DestinationPath $zip -CompressionLevel Optimal -Force
    Write-Host ("Built {0} ({1:N1} MB)" -f $zip, ((Get-Item $zip).Length / 1MB))

    if (Test-Path $issFile) {
        $iscc = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
        if (-not $iscc) {
            $iscc = @(
                "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
                "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
                "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
            ) | Where-Object { Test-Path $_ } | Select-Object -First 1
        }
        if (-not $iscc) {
            throw 'Inno Setup 6 (ISCC.exe) is required to compile app\windows\installer\amirvpn.iss'
        }
        $setupName = "Amirvpn-$version-Windows-Setup-x64"
        & $iscc /Q "/DAppVersion=$version" "/DSourceDir=$appStage" "/DOutputDir=$distDir" "/DOutputName=$setupName" $issFile
        if ($LASTEXITCODE -ne 0) { throw 'Inno Setup compiler failed' }
        Write-Host ("Built {0} ({1:N1} MB)" -f $installerExe, ((Get-Item $installerExe).Length / 1MB))
    } else {
        Write-Warning "Inno Setup script not found at $issFile; skipping Windows installer (.exe) and shipping portable ZIP."
    }
} finally {
    Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
}
