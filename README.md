# Dayslats

![Dayslats: countdowns for macOS, in a window and in desktop widgets](docs/banner.png)

[![Build](https://github.com/stefankommm/dayslats/actions/workflows/build.yml/badge.svg)](https://github.com/stefankommm/dayslats/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/stefankommm/dayslats)](https://github.com/stefankommm/dayslats/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20WidgetKit-orange)

**Not long now.** A free, open-source countdown and progress app for macOS. Track the days left
until a launch, a trip, a deadline or a birthday, in a window and in desktop
widgets.

![The Dayslats window](docs/window-light.png)

<p align="center">
  <img src="docs/widget-desktop.png" width="300" alt="A Dayslats widget on the desktop">
  <br>
  <em>A Dayslats widget on the desktop</em>
</p>

## Features

- **Countdowns with progress.** Every event has a start and an end, so Dayslats
  shows both the days left and how much of the wait is already behind you.
- **Five card styles.** Slats, Grid, Fill, Dial and Numeral.
- **Nine colours** named like paper stock, plus any custom colour.
- **Desktop and Notification Centre widgets** in small, medium and large sizes.
- **Light and dark mode.**
- **Private by design.** No account, no network access, no analytics. Events
  live in one JSON file on your Mac.
- **No Xcode needed.** The whole app, widget extension included, builds with
  the Command Line Tools and one shell script.

## Screenshots

| Light | Dark |
| --- | --- |
| ![Window, light mode](docs/window-light.png) | ![Window, dark mode](docs/window-dark.png) |
| ![Card styles, light mode](docs/cards-light.png) | ![Card styles, dark mode](docs/cards-dark.png) |

Each card is a solid field of the event's colour, with the number set in DIN
Condensed and time drawn as slats.

## Install

### Download

1. Download `Dayslats.dmg` from the [latest release](https://github.com/stefankommm/dayslats/releases/latest).
2. Open it and drag **Dayslats** onto the Applications folder.
3. The app is not notarised by Apple, so clear the download flag once before
   opening it:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Dayslats.app
   ```

Needs macOS 14 (Sonoma) or later on an Apple silicon Mac. If the widgets do not
show up with the downloaded build, build from source instead; that signs the
app for your own Mac.

### Build from source

Needs the Xcode Command Line Tools (`xcode-select --install`). It takes about a
minute.

```sh
git clone https://github.com/stefankommm/dayslats.git
cd dayslats
./build.sh install
```

This compiles the app, copies it to `/Applications` and launches it. To build
without installing, run `./build.sh`; the app lands in `build/Dayslats.app`.
`./build.sh dmg` also packs the installer disk image, `build/Dayslats.dmg`; that
step needs `python3`.

## Using Dayslats

1. Open Dayslats and press **New Event** (or ⌘N).
2. Give it a name and an end date, then press **Add Event**.
3. Pick a style, a colour and an icon. The small and medium widgets at the top
   of the window redraw as you go, so what you see is what lands on the desktop.

Finished events move to their own group at the bottom of the sidebar. The
widgets keep counting after you close the window; Dayslats does not need to
stay open and puts nothing in the menu bar.

### Widgets

<img src="docs/widget-desktop.png" width="240" alt="The Slats widget on the desktop">

![Setting up a widget in Dayslats](docs/widget-setup.png)

1. Select an event and press **Set Up Widget** (or leave **Give it a desktop
   widget** ticked when you add the event). Dayslats gives it the first free
   slot and shows the next steps right there, until the widget is placed.
2. Right-click the desktop and choose **Edit Widgets**.
3. Search for **Dayslats**.
4. Drag the widget for that slot to the desktop or into Notification Centre.

| Widget | Shows |
| --- | --- |
| Slot 1 to Slot 4 | Always the event you assign to that slot in the app |
| Next up | Changes by itself: whichever event ends soonest |
| All events | A list of your countdowns |

The **Widgets** list at the foot of the sidebar shows all four slots at once:
which event each one holds, and whether its widget is on your desktop yet. A
green tick means the widget is out and showing the event.

![The Widgets list in the sidebar](docs/widget-overview.png)

To show an event in a different slot widget, use **Change**; **Remove** takes
it off its widget. The **Next up** and **All events** widgets fill themselves
in and need no setup.

## How it works

```
Sources/Shared   event model, JSON store and the card views (app and widget)
Sources/App      the window and the event studio
Sources/Widget   the WidgetKit extension
Resources        Info.plist files and the widget's sandbox entitlements
scripts          make-icon.swift draws the app icon, render-cards.swift the card sheet
                 render-dmg-background.swift and dmg-settings.py lay out the disk image
                 render-social-preview.swift draws the banner above
build.sh         compiles, assembles the .app bundle and signs it
```

Events are stored in `~/Library/Application Support/Dayslats/events.json`. The
widget extension is sandboxed and has read-only access to that folder.

For development, `Dayslats --snapshot out.png [--dark]` opens the window with demo
events, writes a picture of it and quits without touching your saved events.
`Dayslats --demo` opens the same demo events and stays open; add `--select=N`
to select the Nth event, `--new` to show the New Event sheet, `--calendar` to
open the end date's calendar or `--placed` to act as if the Slot 1 widget were
already on the desktop (`--placed=1,3` for the widgets of other slots).
The window screenshots above are made this way; the card sheets come from
`scripts/render-cards.swift`.

Every push is built on GitHub Actions, and pushing a `v*` tag publishes a
release with `Dayslats.zip` attached.

## Limitations

- **Slots instead of a per-widget event picker.** A "choose event" option on
  each widget needs Xcode's App Intents tooling. Slots are the workaround.
- **Apple silicon only.** The build script targets `arm64`.
- **Not notarised.** Releases are signed ad hoc, because notarising needs a
  paid Apple Developer account.

## Contributing

Issues and pull requests are welcome. If you change how anything looks, please
regenerate the screenshots in `docs/`.

## License

[MIT](LICENSE)
