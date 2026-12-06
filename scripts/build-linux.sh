#!/usr/bin/env bash
# Builds the Linux desktop application and Go core for Amirvpn into:
#   dist/Amirvpn-<version>-Linux-<arch>.tar.gz
#
# Bundle layout inside the archive (amirvpn/):
#   - Flutter Linux release bundle (amirvpn executable, lib/, data/)
#   - core/amirvpn-core  (Go core proxy/API binary)
#   - core/amirvpn-tun   (Go TUN systemd service binary, built with -tags with_gvisor)
#   - core/install-systemd.sh (if present)
#
# Requirements on Ubuntu/Debian:
#   clang cmake ninja-build pkg-config libgtk-3-dev (plus Go and Flutter)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
module="github.com/amirvpn/amirvpn/core"

pubspec="$root/app/pubspec.yaml"
[ -f "$pubspec" ] || { echo "Missing $pubspec" >&2; exit 1; }

version="${APP_VERSION:-$(sed -n 's/^version:[[:space:]]*\([0-9]*\.[0-9]*\.[0-9]*\).*/\1/p' "$pubspec")}"
[ -n "$version" ] || { echo "Could not parse version (major.minor.patch) from app/pubspec.yaml" >&2; exit 1; }

case "$(uname -m)" in
  x86_64 | amd64) flutter_arch=x64; arch=amd64 ;;
  aarch64 | arm64) flutter_arch=arm64; arch=arm64 ;;
  *) echo "Unsupported Linux architecture: $(uname -m)" >&2; exit 1 ;;
esac

# Optional Ed25519 update signing public key
public=""
if [ -n "${AMIRVPN_SIGNING_KEY:-}${AMIRVPN_SIGNING_KEY_FILE:-}" ]; then
  public="$(cd "$root/core" && go run ./tools/sign -public)"
else
  echo "Warning: no AMIRVPN_SIGNING_KEY set; update signature verification will be disabled in this build." >&2
fi

ldflags="-s -w -X $module/internal/version.Current=$version"
[ -z "$public" ] || ldflags="$ldflags -X $module/internal/signing.Key=$public"

# 1. Build Flutter Linux desktop release
(
  cd "$root/app"
  flutter pub get
  flutter build linux --release --no-pub "--dart-define=APP_VERSION=$version"
)

bundle_dir="$root/app/build/linux/$flutter_arch/release/bundle"
[ -d "$bundle_dir" ] || { echo "Flutter Linux bundle not found at $bundle_dir" >&2; exit 1; }

# 2. Assemble stage directory with Flutter bundle + Go binaries
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

app_dir="$stage/amirvpn"
cp -r "$bundle_dir" "$app_dir"
mkdir -p "$app_dir/core"

(
  cd "$root/core"
  CGO_ENABLED=0 GOOS=linux GOARCH="$arch" go build -trimpath \
    -ldflags "$ldflags" \
    -o "$app_dir/core/amirvpn-core" ./cmd/amirvpn-core

  CGO_ENABLED=0 GOOS=linux GOARCH="$arch" go build -tags with_gvisor -trimpath \
    -ldflags "$ldflags" \
    -o "$app_dir/core/amirvpn-tun" ./cmd/amirvpn-tun

  if [ -n "$public" ]; then
    go run ./tools/sign "$app_dir/core/amirvpn-tun"
  fi
)

if [ -f "$root/core/scripts/install-systemd.sh" ]; then
  install -m 0755 "$root/core/scripts/install-systemd.sh" "$app_dir/core/install-systemd.sh"
fi
if [ -f "$root/LICENSE" ]; then
  install -m 0644 "$root/LICENSE" "$app_dir/LICENSE"
fi

# 3. Archive into dist/
mkdir -p "$root/dist"
out="$root/dist/Amirvpn-$version-Linux-$arch.tar.gz"
tar -czf "$out" -C "$stage" --owner=0 --group=0 amirvpn
echo "Built $out ($(du -h "$out" | cut -f1))"
