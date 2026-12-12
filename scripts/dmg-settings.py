# Settings for dmgbuild: what goes in the installer disk image and how its
# window looks. Run through `./build.sh dmg`, which passes the paths in.
# The measurements match scripts/render-dmg-background.swift. Change one, change both.

app = defines["app"]  # noqa: F821 (dmgbuild provides `defines`)

format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}
# No `hide_extensions` here: it marks the app bundle in a way that breaks its
# code signature. Finder hides ".app" by default anyway.

# The mounted volume carries the app's icon.
icon = defines["icon"]  # noqa: F821
background = defines["background"]  # noqa: F821

window_rect = ((200, 120), (640, 400))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

arrange_by = None
icon_size = 112
text_size = 12
icon_locations = {
    "Dayslats.app": (170, 196),
    "Applications": (470, 196),
    # Seen only by people who have Finder show hidden files: keep these out of
    # the picture, below the bottom of the window.
    ".background.tiff": (170, 540),
    ".VolumeIcon.icns": (470, 540),
}
