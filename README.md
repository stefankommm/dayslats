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
- **Repeating countdowns.** Rent, a renewal or a birthday starts over by itself
  every week, month or year, or every so many days, so you add it once.
- **Five card styles.** Slats, Grid, Fill, Dial and Numeral.
- **Nine colours** named like paper stock, plus any custom colour.
- **Desktop and Notification Centre widgets** in small and medium, and a
  list of all events in medium and large.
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

Dayslats starts with one example event, New Year. Press **Set Up Widget** on it
to try a widget straight away, change it, or delete it. For an event of your own:

1. Press **New Event** (or ⌘N).
2. Give it a name and an end date, then press **Add Event**. **Give it a
   desktop widget** starts ticked for your first widget; leave it so.
3. Pick a style, a colour and an icon. The small and medium widgets at the top
   of the window redraw as you go, so what you see is what lands on the desktop.
4. Dayslats has now assigned the event to a numbered slot and shows the three
   steps that follow, with that number in them. For an event added without a
   widget, press **Set Up Widget** to get there.
5. Right-click the desktop, choose **Edit Widgets** and search for **Dayslats**.
6. Drag the widget named for that slot, say **Slot 1**, onto the desktop. In
   Dayslats, a green tick says the widget is showing your event.

More on slots and the other widgets is under [Widgets](#widgets).

The widgets keep counting after you close the window; Dayslats does not need to
stay open and puts nothing in the menu bar.

Changes are saved as you make them, and every one of them can be undone with
⌘Z and redone with ⇧⌘Z: an edit, a delete, a repeat, a widget given to another
event. A name you type or a colour you drag is one step.

The **Event** menu works on the selected event: Rename (or Return in the
list), Duplicate (⌘D), Set Up Widget or Unassign from Widget, and Delete Event (⌘⌫).
Right-click an event in the list to rename, duplicate or delete it. Tab reaches the style, colour
and icon rows, where the arrow keys move the choice.

Drag the sidebar's edge to make it wider or narrower. **View > Hide Sidebar**
(⌃⌘S) puts it away and brings it back.

### When a countdown ends

On its end date a countdown reads **Done today**. From the next day it counts
the days since, and moves to the **Finished** group at the bottom of the
sidebar until you delete it.

For something that comes round again, set **Repeat** to Weekly, Monthly or
Yearly, when you add the event or later. **Custom** takes any other rhythm:
every 10 days, every 2 weeks, every 3 months. The shortest is every 2 days: a
countdown that starts over daily would have nothing to count. A repeating countdown reads **Today**
on its end date and starts over at midnight: the next round runs from the old
end date to the same day one repeat on. The line under the choices
names both dates.

| Light | Dark |
| --- | --- |
| ![A monthly countdown, light mode](docs/repeat-light.png) | ![A monthly countdown, dark mode](docs/repeat-dark.png) |

Rounds are counted from the dates you gave, so rent due on the 31st falls on
28 February and on 31 March again. Widgets roll over too, with the app closed.
A finished countdown can be set to repeat as well; it picks up at the round
that is running now.

### Widgets

<img src="docs/widget-desktop.png" width="240" alt="The Slats widget on the desktop">

![Setting up a widget in Dayslats](docs/widget-setup.png)

1. Select an event and press **Set Up Widget** (or tick **Give it a desktop
   widget** when you add the event; it starts ticked for your first widget). Dayslats gives it the first free
   slot and shows the next steps right there, until the widget is placed.
2. Right-click the desktop and choose **Edit Widgets**.
3. Search for **Dayslats**.
4. Drag the widget for that slot to the desktop or into Notification Centre.
   **Next up** can look the same while your event is the soonest; it moves on
   to another event later, and the slot widget does not.

#### If Dayslats is missing from the widget gallery

Close the widget gallery and open it again: macOS can take a moment to list a
newly installed app, and lists it only once the app has been opened. If it is
still missing with the downloaded build, build from source instead; that signs
the app for your own Mac.

| Widget | Shows |
| --- | --- |
| Slot 1 to Slot 4 | Always the event you assign to that slot in the app |
| Next up | Changes by itself: whichever event ends soonest, of those still counting down |
| All events | A list of your countdowns, soonest first, and how many more there are |

**Widgets**, at the foot of the sidebar, opens a list of all four slots: which
event each one holds, and whether its widget has been placed yet. A green tick
means the widget is out and showing the event. Click a slot to go to its
event, or an empty slot to put the selected event there. The list stays folded
away until you use a slot; click its heading to open or close it. In the list
of events, the number on an event's icon is its slot, green once its widget is
showing.

![The Widgets list in the sidebar](docs/widget-overview.png)

To show an event in a different slot widget, use **Change Slot**; **Unassign** takes
it off its widget. The **Next up** and **All events** widgets fill themselves
in and need no setup.

Click a widget to open Dayslats on the event it shows; in **All events**, click
a row.

Right-click a placed widget to switch between small and medium. Medium adds the
day the event ends and how much of the wait is gone.

If widgets stop updating or come up blank after you replace the app with a
newer copy, open Dayslats once: it restarts its widgets on the first launch of
a new copy.

### Settings

**Dayslats › Settings…** (⌘,) has the choices that hold for the whole app: a
light or dark window whatever your Mac is set to, the style a new event starts
in, and where the events file is. **About Dayslats** has the version and the
credits.

### If Dayslats could not read your events

Nothing is thrown away. Dayslats keeps the file it could not read as
`events-unreadable-…json` beside `events.json` and starts with an empty list.
**Show in Finder**, in the alert or in Settings, takes you to the folder.

- **A newer Dayslats wrote the file** (you went back to an older copy of the
  app): update Dayslats, quit it, move the current `events.json` aside and
  rename the kept copy to `events.json`.
- **The file is damaged:** the kept copy holds the same damaged contents, so
  renaming it will not help by itself. Put back a copy from a backup such as
  Time Machine, or open the kept copy in a text editor: it is plain JSON, and
  a cut-off ending can often be mended by hand.

## How it works

```
Sources/Shared   event model, JSON store and the card views (app and widget)
Sources/App      the window, the event studio and the Settings window
Sources/Widget   the WidgetKit extension
Resources        Info.plist files and the widget's sandbox entitlements
scripts          make-icon.swift draws the app icon, render-cards.swift the card sheet
                 render-dmg-background.swift and dmg-settings.py lay out the disk image
                 render-social-preview.swift draws the banner above
build.sh         compiles, assembles the .app bundle and signs it
```

Events are stored in `~/Library/Application Support/Dayslats/events.json`. The
widget extension is sandboxed and has read-only access to that folder. If the
file cannot be read, Dayslats says so, shows you where it is and keeps a copy
next to it before anything is saved over it. While changes cannot be saved, a
strip along the foot of the window says so.

For development, `Dayslats --snapshot out.png [--dark]` opens the window with demo
events, writes a picture of it and quits without touching your saved events.
`Dayslats --demo` opens the same demo events and stays open; add `--select=N`
to select the Nth event, `--new` to show the New Event sheet, `--calendar` to
open the end date's calendar, `--placed` to act as if the Slot 1 widget were
already on the desktop (`--placed=1,3` for the widgets of other slots),
`--problem` to show the unreadable-file alert or `--focus` to draw the list as
holding the keyboard. `--settings` and `--about` picture the Settings window
and the About panel instead. Set `DAYSLATS_EVENTS` to a path to run the app on
an events file other than the real one.
The window screenshots above are made this way; the card sheets come from
`scripts/render-cards.swift`.

Every push is built on GitHub Actions, and pushing a `v*` tag publishes a
release with `Dayslats.dmg` attached.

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
