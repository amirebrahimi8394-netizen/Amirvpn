#!/usr/bin/env bash
# Generates Markdown release notes for a GitHub Release of Amirvpn.
# Usage: bash scripts/release-notes.sh <version> <release-dir>
set -euo pipefail

version="${1:-}"
release_dir="${2:-release}"

if [ -z "$version" ]; then
  root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  version="$(sed -n 's/^version:[[:space:]]*\([0-9]*\.[0-9]*\.[0-9]*\).*/\1/p' "$root/app/pubspec.yaml")"
fi

cat <<EOF
## Amirvpn v${version}

بیلد خودکار چندپلتفرمی **Amirvpn** برای Windows، Android و Linux.

### فایل‌های منتشرشده (Assets)
EOF

if [ -d "$release_dir" ]; then
  for f in "$release_dir"/*; do
    [ -f "$f" ] || continue
    base="$(basename "$f")"
    case "$base" in
      SHA256SUMS.txt|SHA256SUMS.txt.sig) continue ;;
    esac
    size="$(du -h "$f" | cut -f1)"
    note=""
    case "$base" in
      *-Linux-*.deb) note=" — Ubuntu / Debian (نصب گرافیکی + آیکون منوی برنامه‌ها)" ;;
      *-Linux-*.tar.gz) note=" — Linux پرتابل (همراه با install.sh برای آیکون منو)" ;;
    esac
    echo "- \`$base\` ($size)${note}"
  done
fi

cat <<EOF

### نصب روی Ubuntu / Debian
برای نصب گرافیکی همراه با آیکون در منوی برنامه‌ها، فایل \`.deb\` را دبل‌کلیک کنید یا دستور زیر را اجرا کنید:
\`\`\`bash
sudo apt install ./Amirvpn-${version}-Linux-amd64.deb
\`\`\`
(در سایر توزیع‌های لینوکس، فایل \`.tar.gz\` را استخراج کرده و \`./install.sh\` را اجرا کنید.)
EOF

cat <<'EOF'

### بررسی صحت فایل‌ها (Checksums)
برای اطمینان از سلامت فایل‌های دانلودشده، هش فایل را با `SHA256SUMS.txt` مقایسه کنید:
```bash
sha256sum -c SHA256SUMS.txt --ignore-missing
```
EOF
