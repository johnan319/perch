# dmgbuild settings for LiveDoc. Paths are exported by scripts/build-dmg.sh.
import os

root = os.environ["LIVEDOC_DMG_ROOT"]
app = os.environ["LIVEDOC_DMG_APP"]
background = os.environ["LIVEDOC_DMG_BACKGROUND"]
icon = os.environ["LIVEDOC_DMG_ICON"]

files = [app]
symlinks = {"Applications": "/Applications"}

background = background
icon = icon
icon_size = 112
text_size = 13
icon_locations = {"LiveDoc.app": (170, 222), "Applications": (470, 222)}

window_rect = ((160, 120), (640, 420))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

format = "UDZO"
