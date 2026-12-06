# Prints the Ed25519 public key used to verify Amirvpn updates and TUN service
# replacements (core\internal\signing). Reads the private seed from
# AMIRVPN_SIGNING_KEY (base64, GitHub Secret) or AMIRVPN_SIGNING_KEY_FILE.
# Without a key, prints nothing and emits a warning.
#Requires -Version 7
$ErrorActionPreference = 'Stop'

if (-not ($env:AMIRVPN_SIGNING_KEY -or $env:AMIRVPN_SIGNING_KEY_FILE)) {
    Write-Warning 'No update signing key (AMIRVPN_SIGNING_KEY or AMIRVPN_SIGNING_KEY_FILE): update signature verification will be disabled in this build.'
    return ''
}

$root = Split-Path -Parent $PSScriptRoot
Push-Location (Join-Path $root 'core')
try {
    $public = (go run ./tools/sign -public).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $public) {
        throw 'Failed to derive public key from AMIRVPN_SIGNING_KEY'
    }
    $public
} finally {
    Pop-Location
}
