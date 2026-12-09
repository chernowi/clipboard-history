# clipboard-history

Copy something, copy something else, then paste the first one after all.

Press **Shift+Ctrl+H** and a small list of everything you recently copied or cut
appears, text and images (with thumbnails). Press **Enter** on an entry and it is
put back on the clipboard and pasted into the window you were typing in.

For GNOME on Wayland or X11. It is one Python file that uses about 45 MB of
memory and does nothing between copies.

## Install

```sh
curl -fsSL https://chernowi.github.io/clipboard-history/install.sh | sh
```

- **Debian, Ubuntu and derivatives:** adds a signed APT repository and installs
  the `.deb`, so updates come with your system updates.
- **Fedora, Arch, openSUSE…:** installs one file in `~/.local/bin` and a login
  entry. It installs the GTK 3 Python bindings if they are missing. Run the
  installer again to update.

Either way it starts right away. On its first start it adds the Shift+Ctrl+H
shortcut to GNOME's keyboard settings (delete it there and it stays deleted).

To remove it: `curl -fsSL https://chernowi.github.io/clipboard-history/install.sh | sh -s -- --uninstall`
(add `--purge` to delete your saved history too).

## Using it

| Key | Action |
| --- | --- |
| Shift+Ctrl+H | show the list |
| type | filter (type `image` to see only images) |
| ↑ / ↓ | move |
| Enter or click | put it on the clipboard and paste it |
| Shift+Enter | same, but paste with Ctrl+Shift+V (terminals) |
| Alt+1 … Alt+9 | pick by number |
| Shift+Delete | forget the entry, for good |
| Esc or click away | close |

Cuts (Ctrl+X) and copies (Ctrl+C) are recorded the same way. When an app puts
both text and an image on the clipboard (spreadsheet cells, for example), the
text is kept.

## Privacy

History is saved so it survives reboots, in `~/.local/share/clipboard-history`
(folder mode 0700, files 0600). **Everything you copy is stored there, passwords
included.** Nothing leaves your computer. Forget one entry with Shift+Delete in
the list, or delete the folder to clear all of it.

Limits: the last 50 entries, texts up to 1 MB, at most 15 images / 64 MB of PNG.

## How it works

- **Seeing every copy under Wayland.** A Wayland app only learns about clipboard
  changes while it has focus, so the program runs through XWayland
  (`GDK_BACKEND=x11`). X11 clients get clipboard-owner-change events at any time,
  and GNOME mirrors both clipboards.
- **The shortcut.** Wayland apps can't grab global keys, so GNOME's own
  custom-keybinding settings run `clipboard-history`, which asks the running
  copy to show its list.
- **Pasting.** Typing Ctrl+V into other windows goes through Mutter's
  `org.gnome.Mutter.RemoteDesktop` D-Bus service, which lets the logged-in user
  inject key presses without a prompt.
- **Saving.** Text goes in `history.json`; each image is a PNG named after a hash
  of its pixels. Writes are batched (one second) and atomic, and logging out
  flushes them.

## Build and test

```sh
packaging/build-deb.sh dist          # builds dist/clipboard-history_<version>_all.deb
docker run --rm -v "$PWD":/src:ro ubuntu:24.04 sh -c '
  apt-get update -qq && apt-get install -y -qq /src/dist/*.deb xvfb xauth dbus &&
  sh /src/packaging/smoke-test.sh'   # runs against a virtual X server
```

## Releasing

Bump `VERSION` in `clipboard-history` and add an entry to `packaging/debian/changelog`,
then push a `v*` tag. The workflow builds the `.deb`, smoke-tests it on Ubuntu 22.04,
24.04 and 26.04 and Debian 12 and 13, publishes a GitHub release, and republishes the
GitHub Pages site (signed APT repository + `install.sh`).

One-time setup: enable Pages with the "GitHub Actions" source, and add the repository
secret `APT_SIGNING_KEY` (an armored GPG private key without a passphrase).

The web page and `install.sh` live in `packaging/site/`. Pushing a change there to `main`
runs the Site workflow, which republishes GitHub Pages with the latest release's package,
so the page can change without a new release.

The suggestions form on the page opens a prefilled GitHub issue. To receive suggestions
by email instead, put a [Web3Forms](https://web3forms.com) access key in its
`data-access-key` attribute; the GitHub issue stays available as a link.

## License

MIT
