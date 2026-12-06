# Builds the Windows TUN service (core\cmd\amirvpn-tun) into -Out as
# amirvpn-tun.exe alongside amirvpn-core.exe.
#Requires -Version 7
param(
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$Out,
    [string]$PublicKey
)
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$module = 'github.com/amirvpn/amirvpn/core'
$public = if ($PSBoundParameters.ContainsKey('PublicKey')) { $PublicKey } else { & "$PSScriptRoot\signing-key.ps1" }

New-Item -ItemType Directory -Force $Out | Out-Null

Push-Location "$root\core"
try {
    $env:APP_VERSION = $Version
    go generate ./cmd/amirvpn-tun
    if ($LASTEXITCODE -ne 0) { throw 'go generate failed for amirvpn-tun' }

    # -H windowsgui prevents a console window from flashing when started by the app or Setup.
    $ldflags = "-s -w -H windowsgui -X $module/internal/version.Current=$Version"
    if ($public) { $ldflags += " -X $module/internal/signing.Key=$public" }

    $exe = Join-Path $Out 'amirvpn-tun.exe'
    $env:CGO_ENABLED = '0'
    go build -tags with_gvisor -trimpath -ldflags $ldflags -o $exe ./cmd/amirvpn-tun
    if ($LASTEXITCODE -ne 0) { throw 'go build failed for amirvpn-tun' }

    if ($public) {
        go run ./tools/sign $exe
        if ($LASTEXITCODE -ne 0) { throw 'Signing amirvpn-tun.exe failed' }
    } else {
        Remove-Item "$exe.sig" -ErrorAction SilentlyContinue
    }
} finally {
    Remove-Item Env:APP_VERSION -ErrorAction SilentlyContinue
    Remove-Item Env:CGO_ENABLED -ErrorAction SilentlyContinue
    Pop-Location
}
