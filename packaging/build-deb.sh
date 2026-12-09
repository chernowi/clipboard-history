#!/usr/bin/env bash
# Build the clipboard-history .deb (pure Python, Architecture: all).
#   packaging/build-deb.sh [output-dir]
# Needs: dpkg-deb, gzip.
set -euo pipefail

OUT="${1:-dist}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="$(sed -n 's/^VERSION = "\(.*\)"/\1/p' "$ROOT/clipboard-history")"
APP_ID="io.github.chernowi.ClipboardHistory"
MAINTAINER="${DEB_MAINTAINER:-clipboard-history <chernowi@users.noreply.github.com>}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
PKG="$WORK/pkg"
mkdir -p "$PKG/DEBIAN"

install -Dm755 "$ROOT/clipboard-history" "$PKG/usr/bin/clipboard-history"
# Starts the daemon at login for every user of a GNOME session.
install -Dm644 "$ROOT/data/$APP_ID.desktop" "$PKG/etc/xdg/autostart/$APP_ID.desktop"
sed -i 's|^Exec=clipboard-history|Exec=/usr/bin/clipboard-history|' "$PKG/etc/xdg/autostart/$APP_ID.desktop"
echo "/etc/xdg/autostart/$APP_ID.desktop" > "$PKG/DEBIAN/conffiles"

install -Dm644 "$ROOT/packaging/debian/copyright" "$PKG/usr/share/doc/clipboard-history/copyright"
gzip -9n -c "$ROOT/packaging/debian/changelog" > "$WORK/changelog.Debian.gz"
install -Dm644 "$WORK/changelog.Debian.gz" "$PKG/usr/share/doc/clipboard-history/changelog.Debian.gz"

SIZE="$(du -sk "$PKG/usr" "$PKG/etc" | awk '{s+=$1} END {print s}')"
sed -e "s/@VERSION@/$VERSION/" -e "s/@SIZE@/$SIZE/" -e "s/@MAINTAINER@/$MAINTAINER/" \
    "$ROOT/packaging/debian/control" > "$PKG/DEBIAN/control"

find "$PKG" -type d -exec chmod 755 {} +
mkdir -p "$OUT"
DEB="$OUT/clipboard-history_${VERSION}_all.deb"
dpkg-deb --root-owner-group -Zxz --build "$PKG" "$DEB" >/dev/null
echo "$DEB"
