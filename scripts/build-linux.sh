#!/usr/bin/env bash
# Builds the Linux desktop application and Go core for Amirvpn into:
#   - dist/Amirvpn-<version>-Linux-<arch>.tar.gz  (portable archive + install.sh)
#   - dist/Amirvpn-<version>-Linux-<arch>.deb     (Ubuntu/Debian graphical package)
#
# Bundle layout inside the archive (amirvpn/) and /opt/amirvpn/ (.deb):
#   - Flutter Linux release bundle (amirvpn executable, lib/, data/)
#   - core/amirvpn-core  (Go core proxy/API binary)
#   - core/amirvpn-tun   (Go TUN systemd service binary, built with -tags with_gvisor)
#   - core/install-systemd.sh (if present)
#
# Requirements on Ubuntu/Debian:
#   clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev librsvg2-bin (plus Go and Flutter)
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

# 3. Generate desktop icon (SVG + optional 256x256 PNG) and .desktop metadata
assets_dir="$stage/desktop-assets"
mkdir -p "$assets_dir"

icon_svg="$assets_dir/com.amirvpn.app.svg"
cat > "$icon_svg" <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">
  <defs>
    <linearGradient id="bg" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#070D19"/>
      <stop offset="55%" stop-color="#0D1B32"/>
      <stop offset="100%" stop-color="#071324"/>
    </linearGradient>
    <radialGradient id="glowBlue" cx="25%" cy="20%" r="60%">
      <stop offset="0%" stop-color="#38BDF8" stop-opacity="0.38"/>
      <stop offset="100%" stop-color="#38BDF8" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="glowEmerald" cx="78%" cy="82%" r="60%">
      <stop offset="0%" stop-color="#10B981" stop-opacity="0.35"/>
      <stop offset="100%" stop-color="#10B981" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="shieldBorder" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#38BDF8"/>
      <stop offset="50%" stop-color="#22D3EE"/>
      <stop offset="100%" stop-color="#10B981"/>
    </linearGradient>
    <linearGradient id="shieldFill" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#132645" stop-opacity="0.96"/>
      <stop offset="100%" stop-color="#091324" stop-opacity="0.98"/>
    </linearGradient>
  </defs>
  <rect x="8" y="8" width="240" height="240" rx="54" fill="url(#bg)"/>
  <rect x="8" y="8" width="240" height="240" rx="54" fill="url(#glowBlue)"/>
  <rect x="8" y="8" width="240" height="240" rx="54" fill="url(#glowEmerald)"/>
  <rect x="10" y="10" width="236" height="236" rx="52" fill="none" stroke="url(#shieldBorder)" stroke-opacity="0.32" stroke-width="3"/>
  <path d="M128 38 L196 66 V124 C196 171 167 204 128 220 C89 204 60 171 60 124 V66 Z"
        fill="url(#shieldFill)" stroke="url(#shieldBorder)" stroke-width="7" stroke-linejoin="round"/>
  <path d="M128 56 L180 78 V124 C180 161 158 187 128 201 C98 187 76 161 76 124 V78 Z"
        fill="none" stroke="#38BDF8" stroke-opacity="0.22" stroke-width="2"/>
  <path d="M128 84 L156 160 H141 L135 143 H121 L115 160 H100 Z M128 106 L123 130 H133 Z"
        fill="url(#shieldBorder)"/>
</svg>
EOF

icon_png="$assets_dir/com.amirvpn.app.png"
has_png=0
if command -v rsvg-convert >/dev/null 2>&1; then
  rsvg-convert -w 256 -h 256 "$icon_svg" -o "$icon_png"
  has_png=1
else
  echo "Warning: rsvg-convert not found; skipping 256x256 PNG icon generation (SVG icon will still be installed)." >&2
fi

desktop_file="$assets_dir/com.amirvpn.app.desktop"
cat > "$desktop_file" <<'EOF'
[Desktop Entry]
Name=Amirvpn
GenericName=VPN Client
Comment=Free, open-source VPN client
Exec=/opt/amirvpn/amirvpn %U
Icon=com.amirvpn.app
Terminal=false
Type=Application
Categories=Network;Security;
StartupWMClass=com.amirvpn.app
StartupNotify=true
EOF

mkdir -p "$root/dist"

# 4. Build Debian/Ubuntu package (.deb) with dpkg-deb
deb_dir="$stage/deb"
mkdir -p \
  "$deb_dir/DEBIAN" \
  "$deb_dir/opt/amirvpn" \
  "$deb_dir/usr/bin" \
  "$deb_dir/usr/share/applications" \
  "$deb_dir/usr/share/icons/hicolor/scalable/apps"

chmod 0755 "$deb_dir" "$deb_dir/DEBIAN"

cp -a "$app_dir/." "$deb_dir/opt/amirvpn/"
ln -s /opt/amirvpn/amirvpn "$deb_dir/usr/bin/amirvpn"

install -m 0644 "$desktop_file" "$deb_dir/usr/share/applications/com.amirvpn.app.desktop"
install -m 0644 "$icon_svg" "$deb_dir/usr/share/icons/hicolor/scalable/apps/com.amirvpn.app.svg"
if [ "$has_png" -eq 1 ]; then
  mkdir -p "$deb_dir/usr/share/icons/hicolor/256x256/apps"
  install -m 0644 "$icon_png" "$deb_dir/usr/share/icons/hicolor/256x256/apps/com.amirvpn.app.png"
fi

installed_size="$(du -sk "$deb_dir/opt" "$deb_dir/usr" | awk '{sum+=$1} END {print sum}')"

cat > "$deb_dir/DEBIAN/control" <<EOF
Package: amirvpn
Version: ${version}
Section: net
Priority: optional
Architecture: ${arch}
Installed-Size: ${installed_size}
Depends: libgtk-3-0, liblzma5
Maintainer: Amirvpn Team <amirebrahimi8394-netizen@users.noreply.github.com>
Homepage: https://github.com/amirebrahimi8394-netizen/Amirvpn
Description: Amirvpn - Free, open-source cross-platform VPN client
 Amirvpn is a free, open-source, ad-free VPN desktop client built with
 Flutter and a Go core supporting HTTP/1.1, HTTP/2, HTTP/3, DoH,
 Split Tunneling, and system-wide TUN mode.
EOF
chmod 0644 "$deb_dir/DEBIAN/control"

cat > "$deb_dir/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
EOF
chmod 0755 "$deb_dir/DEBIAN/postinst"

cat > "$deb_dir/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
EOF
chmod 0755 "$deb_dir/DEBIAN/postrm"

deb_out="$root/dist/Amirvpn-$version-Linux-$arch.deb"
dpkg-deb --root-owner-group --build "$deb_dir" "$deb_out"
echo "Built $deb_out ($(du -h "$deb_out" | cut -f1))"

# 5. Add desktop files and portable menu installer into tar.gz bundle
install -m 0644 "$desktop_file" "$app_dir/com.amirvpn.app.desktop"
install -m 0644 "$icon_svg" "$app_dir/com.amirvpn.app.svg"
if [ "$has_png" -eq 1 ]; then
  install -m 0644 "$icon_png" "$app_dir/com.amirvpn.app.png"
fi

cat > "$app_dir/install.sh" <<'EOF'
#!/usr/bin/env bash
# Installs (or uninstalls with --uninstall) the Amirvpn desktop launcher and icon
# for the current user on any Linux distribution.
set -euo pipefail

app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
apps_dir="$data_home/applications"
svg_dir="$data_home/icons/hicolor/scalable/apps"
png_dir="$data_home/icons/hicolor/256x256/apps"

if [ "${1:-}" = "--uninstall" ]; then
  rm -f \
    "$apps_dir/com.amirvpn.app.desktop" \
    "$svg_dir/com.amirvpn.app.svg" \
    "$png_dir/com.amirvpn.app.png"
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$apps_dir" || true
  command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f "$data_home/icons/hicolor" || true
  echo "Amirvpn desktop entry removed."
  exit 0
fi

mkdir -p "$apps_dir" "$svg_dir"
install -m 0644 "$app_dir/com.amirvpn.app.svg" "$svg_dir/com.amirvpn.app.svg"
if [ -f "$app_dir/com.amirvpn.app.png" ]; then
  mkdir -p "$png_dir"
  install -m 0644 "$app_dir/com.amirvpn.app.png" "$png_dir/com.amirvpn.app.png"
fi

escaped_exec="$(printf '%s' "$app_dir/amirvpn" | sed 's/[&|\\]/\\&/g')"
sed "s|^Exec=.*|Exec=${escaped_exec} %U|" "$app_dir/com.amirvpn.app.desktop" > "$apps_dir/com.amirvpn.app.desktop"
chmod 0644 "$apps_dir/com.amirvpn.app.desktop"

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$apps_dir" || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f "$data_home/icons/hicolor" || true

echo "Amirvpn installed to your application menu (pointing to $app_dir/amirvpn)."
EOF
chmod 0755 "$app_dir/install.sh"

# 6. Archive into dist/
out="$root/dist/Amirvpn-$version-Linux-$arch.tar.gz"
tar -czf "$out" -C "$stage" --owner=0 --group=0 amirvpn
echo "Built $out ($(du -h "$out" | cut -f1))"
