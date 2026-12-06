#!/usr/bin/env bash
# Builds the Android APK(s) for Amirvpn (com.amirvpn.app):
#   1. Binds the Go core (core/mobile) into app/android/app/libs/core.aar via gomobile.
#   2. Builds Flutter release APKs (split-per-abi + universal) with hev-socks5-tunnel
#      compiled through Gradle's externalNativeBuild (NDK).
#   3. Copies output APKs into dist/android/.
#
# Signing uses app/android/key.properties (created securely in CI from GitHub Secrets
# and deleted immediately after the build). Never commit keystore files or passwords.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
module="github.com/amirvpn/amirvpn/core"

pubspec="$root/app/pubspec.yaml"
[ -f "$pubspec" ] || { echo "Missing $pubspec" >&2; exit 1; }

version="${APP_VERSION:-$(sed -n 's/^version:[[:space:]]*\([0-9]*\.[0-9]*\.[0-9]*\).*/\1/p' "$pubspec")}"
[ -n "$version" ] || { echo "Could not parse version (major.minor.patch) from app/pubspec.yaml" >&2; exit 1; }

# Ensure Go binaries (gomobile / gobind) are on PATH
export PATH="$(go env GOPATH)/bin:$PATH"

# Verify Android NDK path if not already exported
if [ -z "${ANDROID_NDK_HOME:-}" ] && [ -n "${ANDROID_HOME:-}" ]; then
  gradle_file="$root/app/android/app/build.gradle.kts"
  [ -f "$gradle_file" ] || gradle_file="$root/app/android/app/build.gradle"
  if [ -f "$gradle_file" ]; then
    ndk_ver="$(sed -n 's/.*ndkVersion[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$gradle_file" | head -n 1)"
    if [ -n "$ndk_ver" ] && [ -d "$ANDROID_HOME/ndk/$ndk_ver" ]; then
      export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/$ndk_ver"
    fi
  fi
fi

# 1. Build core.aar via gomobile
mkdir -p "$root/app/android/app/libs"
ldflags="-s -w -X $module/internal/version.Current=$version"

echo "Building Go Android bridge (core.aar) for Amirvpn $version..."
(
  cd "$root/core"
  gomobile bind -target=android -androidapi 24 -trimpath \
    -ldflags "$ldflags" \
    -o ../app/android/app/libs/core.aar ./mobile
)

# 2. Check hev-socks5-tunnel native source presence (informational)
if [ -f "$root/app/android/hev-socks5-tunnel/Android.mk" ]; then
  echo "Detected hev-socks5-tunnel Android.mk; Gradle ndkBuild will compile native tunnel library."
else
  echo "Warning: app/android/hev-socks5-tunnel/Android.mk not found; ensure native TUN bridge is configured in Gradle." >&2
fi

# 3. Build Flutter release APKs
out_dir="$root/dist/android"
rm -rf "$out_dir"
mkdir -p "$out_dir"

(
  cd "$root/app"
  flutter pub get
  flutter build apk --release --split-per-abi "--dart-define=APP_VERSION=$version"
  for abi in arm64-v8a armeabi-v7a x86_64; do
    apk="build/app/outputs/flutter-apk/app-$abi-release.apk"
    if [ -f "$apk" ]; then
      cp "$apk" "$out_dir/Amirvpn-$version-Android-$abi.apk"
    fi
  done

  flutter build apk --release "--dart-define=APP_VERSION=$version"
  cp "build/app/outputs/flutter-apk/app-release.apk" "$out_dir/Amirvpn-$version-Android-universal.apk"
)

ls -lh "$out_dir"
