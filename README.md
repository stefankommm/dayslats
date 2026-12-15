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

### Widgets

![The three steps Dayslats shows for placing a widget](docs/widget-setup.png)

Select an event and press **Set Up Widget**, or tick **Give it a desktop
widget** when you add it. Dayslats assigns it to the first free slot and shows
the steps above until the widget is placed. Drag the widget for that slot to
the desktop or into Notification Centre.

| Widget | Shows |
| --- | --- |
| Slot 1 to Slot 4 | Always the event you assign to that slot in the app |
| Next up | Changes by itself: whichever event ends soonest, of those still counting down |
| All events | A list of your countdowns, soonest first, and how many more there are |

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

### Adding countdowns from scripts and agents

Dayslats needs no plug-in or MCP server. Scripts and coding agents can add countdowns with a URL or by editing the JSON file directly (see also [AGENTS.md](AGENTS.md)).

#### With `dayslats://add`

```text
dayslats://add?title=…&date=YYYY-MM-DD[&start=YYYY-MM-DD][&repeat=weekly|monthly|yearly][&colour=#hex|name][&symbol=…][&style=…]
```

Pass `-g` to `open` so macOS launches or reaches Dayslats in the background without stealing focus, even when the app is closed. Dayslats adds the event, selects it, saves at once and reloads every desktop widget:

```sh
open -g "dayslats://add?title=Flight%20to%20Tokyo&date=2026-12-23&colour=Spruce&symbol=airplane&style=gradient"
```

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/url-add-dark.png">
  <img src="docs/url-add-light.png" alt="Dayslats right after a dayslats://add link added Flight to Tokyo">
</picture>

- `title` and `date` (`YYYY-MM-DD` or ISO-8601) are required.
- `start` defaults to today; `repeat` takes `weekly`, `monthly` or `yearly`.
- `colour` (or `color`) takes a Dayslats colour name (`Marigold`, `Tangerine`, `Vermilion`, `Fuchsia`, `Plum`, `Cobalt`, `Spruce`, `Ink`, `Fog`) or a hex colour (`12735F` or `%2312735F`).
- `symbol` takes any SF Symbol name (defaults to `flag.checkered`); `style` takes `bar` (`Slats`), `dots` (`Grid`), `gradient` (`Fill`), `ring` (`Dial`) or `number` (`Numeral`).
- Invalid links add nothing and explain the problem in a banner at the foot of the window.

#### By editing `events.json` directly

Events live in `~/Library/Application Support/Dayslats/events.json` as a JSON array. While Dayslats is running, it watches the file and its folder (including atomic replace-by-rename), merges outside changes without losing unsaved edits in the window, and reloads widgets.

```json
{
  "id": "550E8400-E29B-41D4-A716-446655440000",
  "title": "Flight to Tokyo",
  "end": "2026-12-23",
  "start": "2026-12-01",
  "style": "gradient",
  "colorHex": "#12735F",
  "symbol": "airplane",
  "slot": 1,
  "recurrence": { "every": 1, "unit": "year" }
}
```

Only `title` and `end` (`YYYY-MM-DD` or ISO-8601) are required; `id` (generated and written back), `start` (today), `style` (`"bar"`), `colorHex` (`"#2346E8"` or a stock colour name) and `symbol` (`"flag.checkered"`) are optional, as are `slot` (`1`–`4`) and `recurrence` (`"weekly"|"monthly"|"yearly"` or `{"every": 1, "unit": "day"|"week"|"month"|"year"}`). A single malformed entry is skipped and reported once in a quiet banner rather than emptying the list.

One-line shell example (no `osascript`, writes atomically):

```sh
python3 -c 'import json,os,uuid; p=os.path.expanduser("~/Library/Application Support/Dayslats/events.json"); os.makedirs(os.path.dirname(p),exist_ok=True); e=json.load(open(p)) if os.path.exists(p) else []; e.append({"id":str(uuid.uuid4()).upper(),"title":"Flight to Tokyo","end":"2026-12-23","symbol":"airplane","colorHex":"#12735F","style":"gradient"}); t=p+".tmp"; f=open(t,"w"); json.dump(e,f,indent=2); f.close(); os.replace(t,p)'
```

### If Dayslats could not read your events

If a single entry inside `events.json` is malformed (for example after a hand edit), Dayslats skips that entry, keeps the rest of your countdowns and shows a quiet banner along the foot of the window with a **Show in Finder** button.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/skipped-banner-dark.png">
  <img src="docs/skipped-banner-light.png" alt="Quiet banner along the foot of the window when one event in events.json could not be read">
</picture>

If the whole file cannot be read, nothing is thrown away. Dayslats keeps the file it could not read as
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
come from `scripts/render-cards.swift`. Set `DAYSLATS_EVENTS_FILE` (or `DAYSLATS_EVENTS`) to a path to run
the app on an events file other than the real one; the widget extension never
honours it. Run `scripts/test-outside-edits.sh` to verify outside edits,
forgiving decoding and `dayslats://add` handling against a temporary file.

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
