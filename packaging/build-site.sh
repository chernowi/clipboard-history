#!/usr/bin/env bash
# Build the whole GitHub Pages site: the web page, install.sh, the signed APT
# repository, and the program itself for per-user installs.
#   packaging/build-site.sh <debs-dir> <site-dir> <gpg-key-id> <base-url> <owner/repo> <version>
# Run from the top of the repository, with GNUPGHOME holding the signing key.
# Used by the Release workflow (fresh package) and the Site workflow (the
# latest release's package, to update the page without a new release).
set -euo pipefail

DEBS="${1:?debs dir}"; SITE="${2:?site dir}"; KEY="${3:?gpg key id}"
BASE="${4:?base url}"; REPO="${5:?owner/repo}"; VERSION="${6:?version}"

packaging/make-apt-repo.sh "$DEBS" "$SITE" "$KEY"

for f in index.html install.sh; do
    sed -e "s|@BASE@|$BASE|g" -e "s|@REPO@|$REPO|g" -e "s|@VERSION@|$VERSION|g" \
        "packaging/site/$f" > "$SITE/$f"
done
if grep -n '@[A-Z]*@' "$SITE/install.sh" "$SITE/index.html"; then echo 'unfilled placeholder' >&2; exit 1; fi

# The per-user install downloads the program itself from the site. Take it
# from the package, so it is always the released version.
DEB=$(ls "$DEBS"/clipboard-history_*_all.deb | head -n1)
dpkg-deb --fsys-tarfile "$DEB" | tar -xO ./usr/bin/clipboard-history > "$SITE/clipboard-history"
test -s "$SITE/clipboard-history"
