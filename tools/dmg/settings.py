# The Mac Pets disk image: the app and an Applications shortcut, over a
# background with paw prints walking from one to the other. Built by
# `make release` from the repo root:
#   dmgbuild -s tools/dmg/settings.py -D app=build/release/MacPets.app "Mac Pets" MacPets.dmg
# Icon positions match background.html; change both together.
import os.path

app = defines.get("app", "build/release/MacPets.app")  # noqa: F821 (dmgbuild provides defines)
name = os.path.basename(app)

format = "ULFO"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents", "Resources", "MacPets.icns")

background = "tools/dmg/background.png"
# 20 taller than the art (420): room for the title bar on any macOS.
window_rect = ((200, 140), (640, 440))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False

icon_size = 104
text_size = 13
icon_locations = {
    name: (170, 205),
    "Applications": (470, 205),
}
