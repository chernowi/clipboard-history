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

fill() { # fill TEMPLATE [extra sed args] -> stdout
    local template=$1; shift
    sed -e "s|@BASE@|$BASE|g" -e "s|@REPO@|$REPO|g" -e "s|@VERSION@|$VERSION|g" "$@" "packaging/site/$template"
}

# The per-user install downloads the program itself from the site. Take it
# from the package, so it is always the released version, and give
# install.sh its checksum.
DEB=$(ls "$DEBS"/clipboard-history_*_all.deb | head -n1)
dpkg-deb --fsys-tarfile "$DEB" | tar -xO ./usr/bin/clipboard-history > "$SITE/clipboard-history"
test -s "$SITE/clipboard-history"
PROGRAM_SHA256=$(sha256sum "$SITE/clipboard-history" | cut -d' ' -f1)

# install.sh first: the page shows its checksum.
fill install.sh -e "s|@PROGRAM_SHA256@|$PROGRAM_SHA256|g" > "$SITE/install.sh"
INSTALL_SHA256=$(sha256sum "$SITE/install.sh" | cut -d' ' -f1)
fill index.html -e "s|@INSTALL_SHA256@|$INSTALL_SHA256|g" > "$SITE/index.html"
if grep -n '@[A-Z0-9_]*@' "$SITE/install.sh" "$SITE/index.html"; then echo 'unfilled placeholder' >&2; exit 1; fi
(cd "$SITE" && sha256sum install.sh clipboard-history > SHA256SUMS)
