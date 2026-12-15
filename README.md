# Dayslats

![Dayslats: countdowns for macOS, in a window and in desktop widgets](docs/banner.png)

[![Build](https://github.com/stefankommm/dayslats/actions/workflows/build.yml/badge.svg)](https://github.com/stefankommm/dayslats/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/stefankommm/dayslats)](https://github.com/stefankommm/dayslats/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20WidgetKit-orange)

**Not long now.** A free, open-source countdown and progress app for macOS.
Track the days left until a launch, a trip, a deadline or a birthday, or count
the days since a day that mattered, in a window and in desktop widgets.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/home-dark.png">
  <img src="docs/home-light.png" alt="Dayslats on Home: Product launch as the next countdown, the year as a strip of slats, every countdown on one timeline, and two count-ups">
</picture>

## Features

- **Home.** The countdown that ends soonest as a poster, the year as a strip
  of slats, and every countdown on one timeline, so you can see what falls
  close together and how much room there is before the next one.
- **Countdowns with progress.** Every event has a start and an end, so Dayslats
  shows the days left and how much of the wait is already behind you.
- **Counting up.** The days since you quit smoking, started the job or moved
  in. A count-up never ends: it works its way from one milestone to the next,
  100 days, a year, two years. Start over at any time and keep the past runs.
- **Ready-made countdowns.** This year, this month, the weekend, Christmas, a
  birthday, a new job: one click adds one, and the ones that count time itself
  never run out.
- **Repeating countdowns.** Rent, a renewal or a birthday starts over by itself
  every week, month or year, or every so many days.
- **Desktop and Notification Centre widgets**: one event in a small or medium
  widget, a list of all events, a **Wall** of 2, 4 or 8 cards with the ones
  you pin first, the time ahead, and **Year in slats**, the whole year a slat
  a day.
- **Six card styles and nine colours**, or any colour of your own. The newest,
  **Tally**, draws one square for each day left.
- **Private by design.** No account, no network access, no analytics. Events
  live in one JSON file on your Mac.
- **Open to scripts and agents.** A `dayslats://add` link adds an event, and
  changes made to the events file while Dayslats is open are taken in.
- **No Xcode needed.** The app and its widget extension build with the Command
  Line Tools and one shell script.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/cards-dark.png">
  <img src="docs/cards-light.png" alt="The six card styles: Slats, Grid, Tally, Fill, Dial and Numeral">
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

Dayslats opens on **Home**, with one example event the first time, New Year.
To add an event of your own and put it on the desktop:

1. Press **New Event** (⌘N), give it a name and an end date, and press **Add
   Event**. Leave **Give it a desktop widget** ticked. (A new event counts
   down; for a day that is behind you, choose **Count up from** at the top.)
2. Open **Look** to pick a style, a colour and an icon. The preview at the top
   of the window redraws as you go; **Small** and **Medium** switch its size.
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

### Home

Home is what Dayslats opens on, and **Home** at the top of the sidebar (⌘T)
brings it back. Under the date, the countdown that ends soonest fills a
poster with its days left, its end date and its wait in squares; click it to
open the event.

Under the poster the year is one row of slats, a slat a day, filled in for
the days behind you. Today is the hollow, taller slat under the caret, and the
day each countdown ends is in its colour, every round of one that repeats
too.

**Ahead** draws every countdown on one timeline that starts today. Each event
has a lane, in the sidebar's order, and its wait is a row of slats: a day each
at **4 weeks** and **3 months**, a week each at **A year**. The taller slat is
the end day, with the days left beside it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/time-ahead-dark.png">
  <img src="docs/time-ahead-light.png" alt="Home at 3 months: the poster, the year strip, and six countdowns as lanes of slats on one timeline">
</picture>

A repeating countdown shows its coming rounds as fainter end marks further
along its lane. An event that ends past the far edge runs out to it, with its
date under **Later**, and finished events are left out. Count-ups have no end
to put on the timeline: under it, **Counting up** has a card for each, with
the milestone it is on the way to. Click a lane or a card to open that event.
Dayslats remembers the horizon you chose.

### The event studio

Click an event in the sidebar to open it. At the top is the event as its
widget, and under that its slot: the steps to place the widget, or a green
tick once it is on the desktop, with **Change Slot** and **Unassign**. Then
come **Counts**, which turns a countdown into a count-up and back, the dates,
and **Repeat**. Click the name to rename the event; the pin at the top right
puts the event on the Wall.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/studio-dark.png">
  <img src="docs/studio-light.png" alt="Thesis deadline open: its medium widget showing in Slot 1, then its dates and repeat, and Look folded away">
</picture>

**Look**, at the foot, holds the style, the colour, the icon and the size of
the preview. Folded away, its row still shows what is chosen.

### Ready-made countdowns

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/ready-made-dark.png">
  <img src="docs/ready-made-light.png" alt="The ready-made countdowns: time itself, counting up, dates everyone has, and starters that need a date">
</picture>

With no events at all, Dayslats shows the ready-made countdowns in place of
Home, and a click adds one. The **New Event** sheet is for an event of your
own and opens on the plain form; **Need an idea?** brings the ready-made ones
up beside it. There a click fills in the form, which you can still change
before you press **Add Event**; a second click on the same one empties it
again. One that is already in your list wears a tick.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/new-event-dark.png">
  <img src="docs/new-event-light.png" alt="The New Event sheet: the plain form, with Need an idea? beside the question for its name">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/ready-made-sheet-dark.png">
  <img src="docs/ready-made-sheet-light.png" alt="The New Event sheet with the ready-made countdowns open beside the form, filled in from This year">
</picture>

| Group | What is in it |
| --- | --- |
| Time itself | This year, This quarter, This month, This week and The weekend |
| Counting up | New job and Smoke-free: the form opens for the day it started |
| Dates everyone has | New Year, Christmas, Halloween, Valentine’s Day, Spring and Summer, and the end of the tax year where it is not the end of the calendar year |
| Yours, with a date | Birthday, Anniversary, Payday, Rent, Holiday and Deadline: the form opens for the date |

The countdowns of time itself follow the calendar, so they always have
something to show: on 10 February **This year** reads “324 days left” under the
name 2027, and at midnight on New Year’s Eve it moves on to 2028. They are
called after what they count, 2027, Q1 2027 or February, until you give them a
name of your own, and their dates are the calendar’s, not yours to set. **The
weekend** counts to the next weekend as your region has it, and reads
**Today** on its first day.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/ready-made-year-dark.png">
  <img src="docs/ready-made-year-light.png" alt="This year as a countdown in February: 2027, 11 % gone, among the other countdowns of time itself">
</picture>

Everything is worked out on your Mac from today’s date and the region it is
set to. Spring and summer begin on the usual date of the equinox or solstice
for your hemisphere, which can be a day out in a given year, and the tax year
ends are a short fixed list (the United Kingdom, Australia, New Zealand, India,
Hong Kong, Pakistan and Bangladesh).

### Counting up

Some dates are behind you and worth keeping count of: the first day at a new
job, a last cigarette, the day you moved in. In the New Event sheet choose
**Count up from** and give the day it started, today or earlier, or start from
**New job** or **Smoke-free** among the ready-made ones. A count-up has no end
date and no repeat, and never moves to Finished; the sidebar keeps these
events in a group of their own, **Counting up**, under the countdowns.
**Counts**, in the window, turns a countdown into a count-up and back.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-new-dark.png">
  <img src="docs/count-up-new-light.png" alt="The New Event sheet set to Count up from, with the ready-made countdowns beside it">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-dark.png">
  <img src="docs/count-up-light.png" alt="A count-up selected in the Dayslats window: Smoke-free for 128 days, with its seven past runs drawn as slats">
</picture>

With no end to measure against, the cards draw the way to the next milestone:
10, 30, 50, 100 and 200 days, then every anniversary. The slats fill towards
100 days and start over towards 200, and Tally has a square for each day still
to go. The medium widget names the milestone ahead and the day it falls on.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-cards-dark.png">
  <img src="docs/count-up-cards-light.png" alt="Count-ups in the six card styles">
</picture>

On the day itself the card reads **100 days today**, or **2 years today**, and
the row in the list says the same. The next day it is back to counting, and
Tally's squares are the days to the milestone after.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/count-up-milestone-cards-dark.png">
  <img src="docs/count-up-milestone-cards-light.png" alt="The same six cards on a milestone day">
</picture>

A count-up takes a slot widget like any other event. **Next up** leaves
count-ups out, and **All events** lists them after the countdowns.

#### Starting over

A streak can break: a cigarette after all, another outage. Choose **Start
Over…** beside the start date, in the **Event** menu (⇧⌘R) or by
right-clicking the event in the sidebar, and pick today or any day back to the
current start. Dayslats saves the run that ended, its dates and length, and
counts from the day you chose. To correct a date without saving a run, click
the date in **Since** instead.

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

### When a countdown ends

On its end date a countdown reads **Done today**. From the next day it counts
the days since, and moves to the **Finished** group at the bottom of the
sidebar until you delete it.

Select a finished countdown and, in place of the widget set-up, the window
says what it was and offers the ways on from it. **Count again** starts a new
countdown from today, as long as the last one or to a date you pick; the
finished one stays in Finished and hands the new one its widget and its place
on the Wall. **Make it repeat** sets it to repeat weekly, monthly or yearly,
and **Delete…** removes it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/finished-dark.png">
  <img src="docs/finished-light.png" alt="A finished countdown selected: 4 days, 31 Jan – 4 Feb, ended 6 days ago, with Count again, Make it repeat and Delete">
</picture>

Click the **Finished** heading to fold the group away; the number beside it
says how many are in it. The **⋯** next to it has **Clear Finished…**, which
asks first and deletes every finished countdown at once. Edit › Undo brings
them all back in one step.

### Repeating countdowns

For something that comes round again, set **Repeat** to Weekly, Monthly or
Yearly, when you add the event or later. **Custom** takes any other rhythm:
every 10 days, every 2 weeks, every 3 months. The shortest is every 2 days. A
repeating countdown reads **Today** on its end date and starts over at
midnight: the next round runs from the old end date to the same day one repeat
on.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/repeat-dark.png">
  <img src="docs/repeat-light.png" alt="A countdown set to repeat monthly">
</picture>

Rounds are counted from the dates you gave, so rent due on the 31st falls on
28 February and on 31 March again. Widgets roll over too, with the app closed.
A finished countdown can be set to repeat as well; it picks up at the round
that is running now.

### Card styles

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/look-dark.png">
  <img src="docs/look-light.png" alt="Look open under Thesis deadline: the preview size, the six styles with Grid chosen, the colours and the icons">
</picture>

**Style**, under **Look**, has six ways to draw an event: **Slats**, **Grid**,
**Tally**, **Fill**, **Dial** and **Numeral**. Most draw how much of the wait
is behind you. Tally draws what is still ahead: one square for each day left,
so ten days is ten squares. The squares are as large as the card allows and
shrink as the count grows. Past what fits, a square stands for several days,
and a line under them says so (**■ = 3 days**), so the squares never disagree
with the number; on the last day they are hours. For a count-up the squares
are the days to the next milestone, which the same line names. **Colour** has
nine colours and a well for any other, and **Icon** a choice of symbols.
**Settings** picks the style a new event starts in.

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
| Time ahead | The next four weeks as a timeline, with a lane for each of your next countdowns |
| Year in slats | Every day of the current year as vertical slats, with your events marked in colour |
| Wall | 2, 4 or 8 cards at once: the events you pin first, then the countdowns that end soonest |

**Widgets**, at the foot of the sidebar, lists the slots in use and one spare:
which event each one holds, and whether its widget has been placed yet. A
green tick means the widget is out and showing the event. Click a slot to go
to its event, or the spare slot to put the selected event there. Under the
slots is a small Year in slats.

![The Widgets list in the sidebar](docs/widget-overview.png)

To show an event in a different slot widget, use **Change Slot**; **Unassign**
takes it off its widget. **Wall**, **Next up**, **All events**, **Time ahead**
and **Year in slats** fill themselves in and need no setup. Click a widget to
open Dayslats on the event it shows, and right-click a placed widget to switch
between its sizes.

**Wall** comes in medium, large and extra large, with 2, 4 or 8 cards. Pin an
event to put it first: right-click it in the sidebar and choose **Pin to the
Wall**, or click the pin across from its name. Pinned events show a small pin in
the sidebar and keep the order you pinned them in. The cards left over go to
the countdowns that end soonest, and to count-ups only once every countdown
has a card. A cell with nothing to show says how to fill it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/wall-dark.png">
  <img src="docs/wall-light.png" width="620" alt="The Wall widget in its three sizes, the large one with a cell to spare">
</picture>

**Time ahead** comes in medium and large. Click a lane to open that event, or
anywhere else on it to open Home in Dayslats.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/time-ahead-widget-dark.png">
  <img src="docs/time-ahead-widget-light.png" width="620" alt="The Time ahead widget, medium and large">
</picture>

**Year in slats** comes in medium and large: every day of this year as a
slat, a column for each week. Past days are dimmed, and today is the one hollow,
taller slat, with a caret above its week. The day each countdown ends takes its
colour, every round of one that repeats, and the day a count-up began. The
large widget adds the months along the top and the next four events below.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/year-in-slats-dark.png">
  <img src="docs/year-in-slats-light.png" width="620" alt="The Year in slats widget, medium and large">
</picture>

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

Dayslats needs no plug-in or MCP server. A script or a coding agent can add an
event with a link, or by editing the events file. [AGENTS.md](AGENTS.md) has
every parameter and the full file format.

#### With `dayslats://add`

```text
dayslats://add?title=…&date=YYYY-MM-DD[&start=…][&repeat=weekly|monthly|yearly][&colour=…][&symbol=…][&style=…][&pin=1]
dayslats://add?title=…&since=YYYY-MM-DD[&colour=…][&symbol=…][&style=…][&pin=1]
dayslats://add?period=year|quarter|month|week[&title=…][&colour=…][&symbol=…][&style=…][&pin=1]
```

The first adds a countdown, the second a count-up from the day given, and the
third a countdown that follows the calendar, such as this month. Pass `-g` to
`open` so that Dayslats does the work in the background, open or closed, and
does not take the keyboard. It adds the event, selects it, saves at once and
updates the widgets:

```sh
open -g "dayslats://add?title=Flight%20to%20Tokyo&date=2027-03-05&colour=Spruce&symbol=airplane&style=gradient"
```

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/url-add-dark.png">
  <img src="docs/url-add-light.png" alt="Dayslats right after a dayslats://add link added Flight to Tokyo">
</picture>

- `colour` (or `color`) takes a Dayslats colour name (`Marigold`, `Tangerine`,
  `Vermilion`, `Fuchsia`, `Plum`, `Cobalt`, `Spruce`, `Ink`, `Fog`) or a hex
  colour (`12735F` or `%2312735F`).
- `symbol` takes any SF Symbol name; `style` takes `bar` (Slats), `dots`
  (Grid), `tally` (Tally), `gradient` (Fill), `ring` (Dial) or `number`
  (Numeral).
- `pin=1` pins the event to the Wall, after the events pinned already.
- A link that cannot be used adds nothing, and a banner at the foot of the
  window says what is wrong with it.

#### By editing `events.json`

Events live in `~/Library/Application Support/Dayslats/events.json`, a JSON
array. While Dayslats is open it watches the file and its folder, also through
a replace by rename, takes in the changes and updates the widgets. Changes
made in the window and not yet saved are kept: the outside edit wins only for
the events the window has not touched.

```json
{
  "title": "Flight to Tokyo",
  "end": "2027-03-05",
  "start": "2027-02-01",
  "style": "gradient",
  "colorHex": "Spruce",
  "symbol": "airplane",
  "recurrence": "yearly"
}
```

Only `title` and `end` are needed (for a count-up, `"countsUp": true` and
`start`); Dayslats fills in the rest and writes an `id` back. Dates are
`YYYY-MM-DD` or ISO-8601. The optional fields are `id`, `start`, `style`,
`colorHex`, `symbol`, `slot`, `pinOrder`, `recurrence`, `countsUp`, `runs` and
`period`, as AGENTS.md describes. One entry that cannot be read is left out
and reported once in a quiet banner, the rest of the list stays, and the
entry is kept in the file as it is.

Write the file in one go, to a temporary file in the same folder renamed over
`events.json`, so that Dayslats never reads it half written:

```sh
python3 -c 'import json,os,uuid; p=os.path.expanduser("~/Library/Application Support/Dayslats/events.json"); os.makedirs(os.path.dirname(p),exist_ok=True); e=json.load(open(p)) if os.path.exists(p) else []; e.append({"id":str(uuid.uuid4()).upper(),"title":"Flight to Tokyo","end":"2027-03-05","symbol":"airplane","colorHex":"#12735F","style":"gradient"}); t=p+".tmp"; f=open(t,"w"); json.dump(e,f,indent=2); f.close(); os.replace(t,p)'
```

### If Dayslats could not read your events

If one entry in `events.json` cannot be read, after an edit by hand say,
Dayslats leaves it out, keeps the rest of your events and says so in a quiet
banner along the foot of the window, with **Show in Finder**. The entry stays
in the file as it is, after your events, whenever Dayslats saves, so nothing
is lost: mend it there and it shows up.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/skipped-banner-dark.png">
  <img src="docs/skipped-banner-light.png" alt="Quiet banner along the foot of the window when one event in events.json could not be read">
</picture>

If the whole file cannot be read, nothing is thrown away. Dayslats keeps the
file it could not read as `events-unreadable-…json` beside `events.json` and
starts with an empty list. **Show in Finder**, in the alert or in Settings,
takes you to the folder.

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
Sources/App      the window: Home, the event studio, the ready-made countdowns
                 and the Settings window
Sources/Widget   the WidgetKit extension
Resources        Info.plist files and the widget's sandbox entitlements
scripts          make-icon.swift draws the app icon, render-cards.swift the card styles
                 render-time-ahead.swift and render-year-in-slats.swift draw those widgets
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
`Snapshot` comment in `Sources/App/DayslatsApp.swift`: `--select=N` opens an
event and `--look` its Look, `--empty`, `--ideas` and `--ready=year` picture
the ready-made countdowns, `--up` and `--since=100` count-ups, `--ahead=months`
the timeline at 3 months, and `--folded` and `--clear` the Finished group.
Every picture on this page is taken on one day, with `--today=2027-02-10`, in
a window 950 points tall, with `--height=950`. A snapshot shows no window and
does not take the keyboard. The window pictures are framed with
`scripts/frame-shot.swift`; the card styles come from
`scripts/render-cards.swift`, which takes `--up` and `--milestone` for
count-ups, `--runs` for past runs and `--wall` for the Wall widget, the Time
ahead widget from `scripts/render-time-ahead.swift` and the Year in slats
widget from `scripts/render-year-in-slats.swift`.

Set `DAYSLATS_EVENTS_FILE` to a path to run the app on an events file other
than the real one; the widgets never use it. `scripts/test-outside-edits.sh`
checks outside edits, the forgiving reading and `dayslats://add` against a
file of its own in a temporary folder. Every push is built on GitHub Actions,
and pushing a `v*` tag publishes a release with `Dayslats.dmg` attached.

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
