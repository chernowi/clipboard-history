"""Helpers for packaging/smoke-test.sh (run with the system python3).

  smoke-test.py copy    put a text, then an image, on the X11 clipboard
  smoke-test.py check   assert the saved history holds both, owner-only
"""
import json
import os
import stat
import sys

os.environ["GDK_BACKEND"] = "x11"

import gi  # noqa: E402

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk  # noqa: E402

TEXT = "smoke-test text\nsecond line"


def copy():
    clip = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
    image = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, 64, 48)
    image.fill(0x3366CCFF)
    GLib.timeout_add(300, lambda: clip.set_text(TEXT, -1) and False)
    GLib.timeout_add(1300, lambda: clip.set_image(image) and False)
    # Stay the clipboard owner long enough for the daemon to read both.
    GLib.timeout_add(2600, lambda: Gtk.main_quit() and False)
    Gtk.main()


def check():
    data = os.path.join(GLib.get_user_data_dir(), "clipboard-history")
    with open(os.path.join(data, "history.json")) as f:
        items = json.load(f)
    print("history:", items)
    assert items[0].get("image") and (items[0]["w"], items[0]["h"]) == (64, 48), items
    assert items[1].get("text") == TEXT, items
    for name in ["history.json", items[0]["image"]]:
        mode = stat.S_IMODE(os.stat(os.path.join(data, name)).st_mode)
        assert mode == 0o600, (name, oct(mode))
    assert stat.S_IMODE(os.stat(data).st_mode) == 0o700
    print("smoke test passed")


{"copy": copy, "check": check}[sys.argv[1]]()
