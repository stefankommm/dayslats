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

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/window-dark.png">
  <img src="docs/window-light.png" alt="The Dayslats window: a list of countdowns, and the selected one as its small and medium widget">
</picture>

## Features

- **Countdowns with progress.** Every event has a start and an end, so Dayslats
  shows the days left and how much of the wait is already behind you.
- **Repeating countdowns.** Rent, a renewal or a birthday starts over by itself
  every week, month or year, or every so many days.
- **Counting up.** The days since you quit smoking, started the job or moved
  in. A count-up never ends: it works its way from one milestone to the next,
  100 days, a year, two years. Start over at any time and keep the past runs.
- **Desktop and Notification Centre widgets**, small and medium, plus a list
  of all events in medium and large.
- **Five card styles and nine colours**, or any colour of your own.
- **Private by design.** No account, no network access, no analytics. Events
  live in one JSON file on your Mac.
- **No Xcode needed.** The app and its widget extension build with the Command
  Line Tools and one shell script.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/cards-dark.png">
  <img src="docs/cards-light.png" alt="The five card styles: Slats, Grid, Fill, Dial and Numeral">
</picture>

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

Dayslats starts with one example event, New Year. Change it, delete it, or add
an event of your own:

1. Press **New Event** (⌘N), give it a name and an end date, and press **Add
   Event**. Leave **Give it a desktop widget** ticked.
2. Pick a style, a colour and an icon. The small and medium widgets at the top
   of the window redraw as you go.
3. Dayslats has assigned the event to a numbered slot, say **Slot 1**, and
   shows the three steps that put it on the desktop.
4. Right-click the desktop, choose **Edit Widgets** and search for **Dayslats**.
5. Drag the **Slot 1** widget onto the desktop. Back in Dayslats, a green tick
   says the widget is showing your event.

<p align="center">
  <img src="docs/widget-desktop.png" width="260" alt="A Dayslats widget on the desktop">
</p>

The widgets keep counting after you close the window; Dayslats does not need to
stay open and puts nothing in the menu bar.

Changes are saved as you make them, and each one can be undone with ⌘Z. The
**Event** menu, and a right-click in the list, rename, duplicate (⌘D) and
delete (⌘⌫) the selected event.

### When a countdown ends

On its end date a countdown reads **Done today**. From the next day it counts
the days since, and moves to the **Finished** group at the bottom of the
sidebar until you delete it.

For something that comes round again, set **Repeat** to Weekly, Monthly or
Yearly, when you add the event or later. **Custom** takes any other rhythm:
every 10 days, every 2 weeks, every 3 months. The shortest is every 2 days. A repeating
countdown reads **Today** on its end date and starts over at midnight: the next
round runs from the old end date to the same day one repeat on.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/repeat-dark.png">
  <img src="docs/repeat-light.png" alt="A countdown set to repeat monthly">
</picture>

Rounds are counted from the dates you gave, so rent due on the 31st falls on
28 February and on 31 March again. Widgets roll over too, with the app closed.
A finished countdown can be set to repeat as well; it picks up at the round
that is running now.

### Counting up

Some dates are behind you and worth keeping count of: the first day at a new
job, a last cigarette, the day you moved in. In the New Event sheet choose
**Count up from** and give the day it started, today or earlier. A count-up
has no end date and no repeat, and never moves to Finished; the sidebar keeps
these events in a group of their own, **Counting up**, under the countdowns.
**Counts**, in the window, turns a countdown into a count-up and back.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-dark.png">
  <img src="docs/count-up-light.png" alt="Smoke-free for 128 days, with seven past runs drawn as slats">
</picture>

With no end to measure against, the cards draw the way to the next milestone:
10, 30, 50, 100 and 200 days, then every anniversary. The slats fill towards
100 days and start over towards 200. The **Since** row gives the next
milestone and the day it falls on.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-cards-dark.png">
  <img src="docs/count-up-cards-light.png" alt="Count-ups in the five card styles">
</picture>

On the day itself a small diamond marks the milestone. The card reads
**100 days today**, or **2 years today**, and the row in the list says the
same. The next day it is back to counting.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-milestone-cards-dark.png">
  <img src="docs/count-up-milestone-cards-light.png" alt="The same five cards on a milestone day">
</picture>

A count-up takes a slot widget like any other event. **Next up** leaves
count-ups out, and **All events** lists them after the countdowns.

#### Starting over

Watered the plants again? Choose **Start Over…** beside the start date,
in the **Event** menu (⇧⌘R) or by right-clicking the event in the sidebar.
Choose today or any day back to the current start. Dayslats saves the run's
dates and length, then counts from the day you chose. To correct a date
without saving a run, click the date in **Since** instead.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-start-over-dark.png">
  <img src="docs/count-up-start-over-light.png" alt="Start Over with today selected and a 128-day run to save">
</picture>

**Past runs** keeps the last 100 completed runs. Taller slats mean longer
runs. The last slat, in full colour, is the current run. The best, count
and average cover just the completed ones. Scroll sideways to see older
runs, hover over a slat for its dates, or right-click it to **Remove Run**.
⌘Z undoes either starting over or removing a run.

Once the current run passes the longest saved one, the medium widget
reads **Best run yet**. Until then it shows the previous best where it fits.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-runs-dark.png">
  <img src="docs/count-up-runs-light.png" alt="Medium cards showing Best run yet and a previous best of 128 days">
</picture>

### Widgets

![The three steps Dayslats shows for placing a widget](docs/widget-setup.png)

Select an event and press **Set Up Widget**, or tick **Give it a desktop
widget** when you add it. Dayslats assigns it to the first free slot and shows
the steps above until the widget is placed. Drag the widget for that slot to
the desktop or into Notification Centre.

| Widget | Shows |
| --- | --- |
| Slot 1 to Slot 4 | Always the event you assign to that slot in the app |
| Next up | Changes by itself: whichever countdown ends soonest, of those still counting down |
| All events | A list of your countdowns, soonest first, then your count-ups, and how many more there are |

**Widgets**, at the foot of the sidebar, lists all four slots: which event each
one holds, and whether its widget has been placed yet. A green tick means the
widget is out and showing the event. Click a slot to go to its event, or an
empty slot to put the selected event there.

![The Widgets list in the sidebar](docs/widget-overview.png)

To show an event in a different slot widget, use **Change Slot**; **Unassign**
takes it off its widget. **Next up** and **All events** fill themselves in and
need no setup. Click a widget to open Dayslats on the event it shows, and
right-click a placed widget to switch between small and medium.

If widgets stop updating or come up blank after you replace the app with a
newer copy, open Dayslats once: it restarts its widgets on the first launch of
a new copy.

#### If Dayslats is missing from the widget gallery

Close the widget gallery and open it again: macOS can take a moment to list a
newly installed app, and lists it only once the app has been opened. If it is
still missing with the downloaded build, build from source instead; that signs
the app for your own Mac.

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
  renaming it will not help by itself. Quit Dayslats first, so it does not
  save over what you put back. Then restore `events.json` from a backup such
  as Time Machine, or mend the kept copy in a text editor and rename it to
  `events.json`: it is plain JSON, and a cut-off ending can often be mended by
  hand.

## How it works

```
Sources/Shared   event model, JSON store and the card views (app and widget)
Sources/App      the window, the event studio and the Settings window
Sources/Widget   the WidgetKit extension
Resources        Info.plist files and the widget's sandbox entitlements
scripts          make-icon.swift draws the app icon, render-cards.swift the card styles
                 frame-shot.swift frames a window picture for this page
                 render-dmg-background.swift and dmg-settings.py lay out the disk image
                 render-social-preview.swift draws the banner above
build.sh         compiles, assembles the .app bundle and signs it
```

Events are stored in `~/Library/Application Support/Dayslats/events.json`. The
widget extension is sandboxed and has read-only access to that folder. If the
file cannot be read, Dayslats says so, shows you where it is and keeps a copy
next to it before anything is saved over it. While changes cannot be saved, a
strip along the foot of the window says so.

For development, `Dayslats --demo` opens the window on demo events without
touching your saved ones, and `Dayslats --snapshot out.png [--dark]` writes a
picture of it and quits. The flags that pick what is shown are listed in the
`Snapshot` comment in `Sources/App/DayslatsApp.swift`. The window pictures above
are made this way and framed with `scripts/frame-shot.swift`; the card styles
come from `scripts/render-cards.swift`. Set `DAYSLATS_EVENTS` to a path to run
the app on an events file other than the real one.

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
