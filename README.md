# Dayslats

[![Build](https://github.com/stefankommm/dayslats/actions/workflows/build.yml/badge.svg)](https://github.com/stefankommm/dayslats/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/stefankommm/dayslats)](https://github.com/stefankommm/dayslats/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20WidgetKit-orange)

**Not long now.** A free, open-source countdown and progress app for macOS. Track the days left
until a launch, a trip, a deadline or a birthday, in a window, in the menu bar
and in desktop widgets.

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
- **Menu bar item** showing the next event at a glance.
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

1. Download `Dayslats.zip` from the [latest release](https://github.com/stefankommm/dayslats/releases/latest).
2. Unzip it and move **Dayslats** to your Applications folder.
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

## Using Dayslats

1. Open Dayslats and press **+** to add an event.
2. Give it a name, a start date and an end date.
3. Pick a style, a colour and an icon.

The next event to finish appears in the menu bar. Finished events move to their
own group at the bottom of the sidebar.

### Widgets

<img src="docs/widget-desktop.png" width="240" alt="The Slats widget on the desktop">

1. Right-click the desktop and choose **Edit Widgets**.
2. Search for **Dayslats**.
3. Drag a widget to the desktop or into Notification Centre.

| Widget | Shows |
| --- | --- |
| Next up | The event that ends soonest |
| All events | A list of your countdowns |
| Slot 1 to Slot 4 | The event you assign to that slot in the app |

To choose what a slot widget shows, select an event in the app and set
**Widget → Slot**.

## How it works

```
Sources/Shared   event model, JSON store and the card views (app and widget)
Sources/App      the window, editor and menu bar item
Sources/Widget   the WidgetKit extension
Resources        Info.plist files and the widget's sandbox entitlements
scripts          make-icon.swift draws the app icon, render-cards.swift the card sheet
build.sh         compiles, assembles the .app bundle and signs it
```

Events are stored in `~/Library/Application Support/Dayslats/events.json`. The
widget extension is sandboxed and has read-only access to that folder.

For development, `Dayslats --snapshot out.png [--dark]` opens the window with demo
events, writes a picture of it and quits without touching your saved events.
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
