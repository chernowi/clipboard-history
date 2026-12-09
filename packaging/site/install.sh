#!/bin/sh
# One-command installer for clipboard-history.
#
#   curl -fsSL @BASE@/install.sh | sh
#   curl -fsSL @BASE@/install.sh | sh -s -- --uninstall
#
# How it installs:
#   - Debian, Ubuntu and derivatives: the signed APT repository and the .deb,
#     so updates arrive with the rest of the system.
#   - Anything else (Fedora, Arch, openSUSE...): one file in ~/.local/bin plus
#     a login entry, no root needed beyond the GTK bindings it depends on
#     (installed with the system package manager if missing).
# Either way the program starts for you right away, and on its first start
# adds the Shift+Ctrl+H shortcut to GNOME.
# Ubuntu releases past their end of life have their packages moved to
# old-releases.ubuntu.com; the installer offers to point APT there first.
#
# Options: --user (per-user install even on Debian/Ubuntu), --uninstall,
# --purge (with --uninstall: also delete your saved history), --yes (don't ask).
#
# Everything is inside functions and main runs on the last line, so a
# download cut short does nothing.
set -eu

BASE="@BASE@"
VERSION="@VERSION@"
# SHA-256 of the program this installer downloads for per-user installs.
PROGRAM_SHA256="@PROGRAM_SHA256@"

APP_ID=io.github.chernowi.ClipboardHistory
KEYRING=/etc/apt/keyrings/clipboard-history.gpg
SOURCES=/etc/apt/sources.list.d/clipboard-history.sources
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN_DIR="$HOME/.local/bin"
USER_BIN="$BIN_DIR/clipboard-history"
USER_AUTOSTART="$CONFIG_HOME/autostart/$APP_ID.desktop"
ASSUME_YES=""

say() { printf '%s\n' "$*"; }
die() { printf 'clipboard-history: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

fetch() { # fetch URL FILE
    if have curl; then curl -fsSL --retry 3 -o "$2" "$1"
    elif have wget; then wget -q -O "$2" "$1"
    else die "needs curl or wget"; fi
}

sha256_of() {
    if have sha256sum; then sha256sum "$1" | cut -d' ' -f1
    elif have shasum; then shasum -a 256 "$1" | cut -d' ' -f1
    else die "needs sha256sum to check the download"; fi
}

url_exists() {
    if have curl; then curl -fsIL --max-time 20 -o /dev/null "$1"
    else wget -q --spider --timeout=20 "$1"; fi
}

as_root() {
    if [ "$(id -u)" -eq 0 ]; then "$@"
    elif have sudo; then sudo "$@"
    else die "needs root for: $*  (or run with --user)"; fi
}

# Ask a yes/no question on the terminal (stdin is this script when piped).
confirm() {
    [ -n "$ASSUME_YES" ] && return 0
    # A subshell, because a failed redirection would end the script in sh.
    (exec </dev/tty) 2>/dev/null || return 1
    printf '%s [Y/n] ' "$1" >/dev/tty
    read -r answer </dev/tty || answer=n
    case "$answer" in ""|y|Y|yes|Yes|s|S|si|Si) return 0;; *) return 1;; esac
}

os_field() { # os_field KEY  -> value from /etc/os-release
    [ -r /etc/os-release ] || return 0
    sed -n "s/^$1=//p" /etc/os-release | tr -d '"' | head -n 1
}

# ---- Ubuntu past end of life -------------------------------------------

# When an Ubuntu release reaches end of life its archive moves from
# archive.ubuntu.com to old-releases.ubuntu.com, and apt-get update fails
# until sources point there. Offer to make that change.
fix_eol_ubuntu() {
    [ "$(os_field ID)" = ubuntu ] || return 0
    codename=$(os_field VERSION_CODENAME)
    [ -n "$codename" ] || return 0
    url_exists "http://archive.ubuntu.com/ubuntu/dists/$codename/Release" && return 0
    url_exists "http://old-releases.ubuntu.com/ubuntu/dists/$codename/Release" || return 0

    files=$(grep -lsE '(archive|security)\.ubuntu\.com' /etc/apt/sources.list \
                /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources || true)
    [ -n "$files" ] || return 0

    say "$(os_field PRETTY_NAME) has reached its end of life: its packages moved to"
    say "old-releases.ubuntu.com, so APT can't download anything until it points there."
    say "(Upgrading to a supported release is the long-term fix.)"
    if ! confirm "Point APT at old-releases.ubuntu.com now? The old files are kept in /var/backups/clipboard-history."; then
        die "not changed. Run this again with '| sh -s -- --yes' to allow it, or replace archive.ubuntu.com and security.ubuntu.com with old-releases.ubuntu.com yourself in: $files"
    fi
    as_root mkdir -p /var/backups/clipboard-history
    for f in $files; do
        as_root cp -p "$f" "/var/backups/clipboard-history/$(basename "$f").$(date +%Y%m%d%H%M%S)"
        as_root sed -i -E 's#https?://([a-z0-9-]+\.)?(archive|security)\.ubuntu\.com/ubuntu#http://old-releases.ubuntu.com/ubuntu#g' "$f"
    done
    say "APT now uses old-releases.ubuntu.com."
}

# ---- shared steps ------------------------------------------------------

check_desktop() {
    case ":${XDG_CURRENT_DESKTOP:-}:" in
        *GNOME*) ;;
        *) say "Note: clipboard-history is made for GNOME. On other desktops it records"
           say "what you copy, but the Shift+Ctrl+H shortcut and auto-paste need GNOME." ;;
    esac
}

# Ask a running copy to stop (it saves its history first). Harmless when none runs.
stop_running() {
    for b in /usr/bin/clipboard-history "$USER_BIN"; do
        [ -x "$b" ] && "$b" --quit >/dev/null 2>&1 || true
    done
}

# Start the program now, so nobody has to log out and in. Needs a graphical session.
start_now() {
    if [ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]; then
        say "It starts at your next login (no desktop session here to start it in)."
        return 0
    fi
    if have setsid; then setsid "$1" --daemon >/dev/null 2>&1 </dev/null &
    else nohup "$1" --daemon >/dev/null 2>&1 </dev/null & fi
    say "Started. Copy something, then press Shift+Ctrl+H."
}

# Files from a per-user install, which take precedence over the package's.
# Also removes the login entry an older hand-made setup used.
remove_user_install() {
    if [ -f "$USER_BIN" ] && grep -q 'ClipboardHistory\|clipboard history' "$USER_BIN" 2>/dev/null; then
        rm -f "$USER_BIN"
    fi
    rm -f "$USER_AUTOSTART"
    legacy="$CONFIG_HOME/autostart/clipboard-history.desktop"
    if [ -f "$legacy" ] && grep -q 'clipboard-history --daemon' "$legacy"; then rm -f "$legacy"; fi
}

# ---- APT ---------------------------------------------------------------

install_apt() {
    say "Adding the clipboard-history APT repository (you may be asked for your password)…"
    fetch "$BASE/clipboard-history.gpg" "$TMP/clipboard-history.gpg"
    printf 'Types: deb\nURIs: %s\nSuites: stable\nComponents: main\nSigned-By: %s\n' \
        "$BASE" "$KEYRING" > "$TMP/clipboard-history.sources"
    as_root install -d -m 0755 /etc/apt/keyrings
    as_root install -m 0644 "$TMP/clipboard-history.gpg" "$KEYRING"
    as_root install -m 0644 "$TMP/clipboard-history.sources" "$SOURCES"
    as_root apt-get update </dev/null
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y clipboard-history </dev/null
    stop_running
    remove_user_install
    say ""
    say "clipboard-history $(dpkg-query -W -f '${Version}' clipboard-history) installed."
    say "Updates come with your normal system updates."
    start_now /usr/bin/clipboard-history
}

# ---- per-user install --------------------------------------------------

# The program needs the system Python with the GTK 3 bindings (a conda or
# pyenv python on PATH usually lacks them, which is why the script's first
# line names /usr/bin/python3).
gtk_ok() {
    /usr/bin/python3 -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk, GdkPixbuf' 2>/dev/null
}

ensure_gtk() {
    gtk_ok && return 0
    say "Installing the GTK 3 Python bindings (you may be asked for your password)…"
    if have dnf; then as_root dnf install -y python3-gobject gtk3 </dev/null
    elif have pacman; then as_root pacman -S --needed --noconfirm python-gobject gtk3 </dev/null
    elif have zypper; then as_root zypper --non-interactive install python3-gobject typelib-1_0-Gtk-3_0 </dev/null
    elif have apt-get; then
        as_root apt-get update -qq </dev/null
        as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y python3-gi gir1.2-gtk-3.0 </dev/null
    else return 1; fi
    gtk_ok
}

install_user() {
    ensure_gtk || die "needs Python 3 with the GTK 3 bindings at /usr/bin/python3. Debian/Ubuntu: python3-gi gir1.2-gtk-3.0. Fedora: python3-gobject gtk3. Arch: python-gobject gtk3."
    say "Downloading clipboard-history $VERSION…"
    fetch "$BASE/clipboard-history" "$TMP/clipboard-history"
    [ "$(sha256_of "$TMP/clipboard-history")" = "$PROGRAM_SHA256" ] ||
        die "the downloaded program doesn't match this installer's checksum, so nothing was installed. If the site was updated in the last few minutes, try again; otherwise please report it."
    stop_running
    mkdir -p "$BIN_DIR" "$CONFIG_HOME/autostart"
    install -m 0755 "$TMP/clipboard-history" "$USER_BIN"
    printf '[Desktop Entry]\nType=Application\nName=Clipboard History\nComment=Remembers what you copy; Shift+Ctrl+H shows the list\nExec=%s --daemon\nIcon=edit-paste\nNoDisplay=true\nOnlyShowIn=GNOME;\nX-GNOME-Autostart-enabled=true\n' \
        "$USER_BIN" > "$USER_AUTOSTART"
    legacy="$CONFIG_HOME/autostart/clipboard-history.desktop"
    if [ -f "$legacy" ] && grep -q 'clipboard-history --daemon' "$legacy"; then rm -f "$legacy"; fi
    say ""
    say "clipboard-history $VERSION installed in $USER_BIN."
    say "To update, run this installer again."
    case ":$PATH:" in *":$BIN_DIR:"*) ;; *) say "(Add $BIN_DIR to PATH to run it from a terminal.)";; esac
    start_now "$USER_BIN"
}

# ---- uninstall ---------------------------------------------------------

uninstall() {
    found=""
    # Remove the GNOME shortcut first, with whichever copy is still around.
    for b in /usr/bin/clipboard-history "$USER_BIN"; do
        if [ -x "$b" ]; then "$b" --remove-shortcut >/dev/null 2>&1 || true; break; fi
    done
    stop_running
    if have dpkg-query && dpkg-query -W -f '${Status}' clipboard-history 2>/dev/null | grep -q 'ok installed'; then
        found=1
        say "Removing the clipboard-history package…"
        as_root apt-get remove -y clipboard-history </dev/null
    fi
    if [ -e "$SOURCES" ] || [ -e "$KEYRING" ]; then
        found=1
        as_root rm -f "$SOURCES" "$KEYRING"
        say "Removed the APT repository."
    fi
    if [ -e "$USER_BIN" ] || [ -e "$USER_AUTOSTART" ]; then
        found=1
        remove_user_install
        say "Removed the per-user install."
    fi
    [ -n "$found" ] || say "clipboard-history is not installed."
    if [ -n "$PURGE" ]; then
        rm -rf "$DATA_HOME/clipboard-history" "$CONFIG_HOME/clipboard-history"
        say "Deleted your saved history."
    elif [ -d "$DATA_HOME/clipboard-history" ]; then
        say "Your saved history is still in $DATA_HOME/clipboard-history."
        say "Delete it with: rm -rf $DATA_HOME/clipboard-history  (or run this again with --uninstall --purge)"
    fi
}

main() {
    mode=auto
    PURGE=""
    for arg in "$@"; do
        case "$arg" in
            --user) mode=user ;;
            --uninstall) mode=uninstall ;;
            --purge) PURGE=1 ;;
            -y|--yes) ASSUME_YES=1 ;;
            -h|--help) say "Usage: curl -fsSL $BASE/install.sh | sh -s -- [--user|--uninstall [--purge]] [--yes]"; exit 0 ;;
            *) die "unknown option: $arg" ;;
        esac
    done
    [ "$(uname -s)" = Linux ] || die "clipboard-history runs on Linux only"
    [ "$(id -u)" -ne 0 ] || [ -n "${SUDO_USER:-}" ] || say "Warning: running as root installs for root's session, not for a desktop user."

    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT INT TERM

    case "$mode" in
        uninstall) uninstall ;;
        user) check_desktop; install_user ;;
        auto)
            check_desktop
            if have apt-get && have dpkg; then
                fix_eol_ubuntu
                install_apt
            else
                install_user
            fi ;;
    esac
}

main "$@"
