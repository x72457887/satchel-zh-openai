# dmgbuild settings: the look of the Satchel disk image. Used by scripts/build_app.sh when dmgbuild is installed.
import os

app = defines.get("app", "build/Satchel.app")      # noqa: F821  (provided by dmgbuild)
background = defines.get("background", "Resources/dmg/background.png")  # noqa: F821

format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}
background = background
default_view = "icon-view"
show_icon_preview = False
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
window_rect = ((200, 140), (660, 400))
icon_size = 128
text_size = 13
arrange_by = None
icon_locations = {
    os.path.basename(app): (170, 205),
    "Applications": (490, 205),
}
