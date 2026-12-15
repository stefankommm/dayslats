# Adding countdowns to Dayslats

Dayslats needs no MCP server or plug-in. Add a countdown either with the `dayslats://add` URL scheme (recommended: it works when the app is closed and reloads desktop widgets immediately) or by editing `events.json` directly.

## 1. URL scheme (recommended)

```text
dayslats://add?title=…&date=YYYY-MM-DD[&start=YYYY-MM-DD][&repeat=weekly|monthly|yearly][&colour=#hex|name][&symbol=…][&style=…][&pin=1]
dayslats://add?title=…&since=YYYY-MM-DD[&colour=…][&symbol=…][&style=…][&pin=1]
dayslats://add?period=year|quarter|month|week[&title=…][&colour=…][&symbol=…][&style=…][&pin=1]
```

The first form adds a countdown, the second a count-up (days since a day,
never ending), the third a countdown that follows the calendar (this year,
this quarter, this month or this week) and starts over by itself.

Use `open -g` so macOS adds the event in the background without stealing focus, whether Dayslats is running or closed:

```sh
open -g "dayslats://add?title=Flight%20to%20Tokyo&date=2026-12-23&colour=Spruce&symbol=airplane&style=gradient"
```

Parameters:

| Parameter | Required | Values |
| --- | --- | --- |
| `title` | Yes, except with `period` | Event name (`%20` or `+` for spaces; encode literal `+` as `%2B`). With `period` and no title, the event is called after the stretch it is on (`2027`, `Q1 2027`, `February`). |
| `date` | Yes for a countdown | End date: `YYYY-MM-DD` (local midnight) or ISO-8601 timestamp. `end` is accepted too. Today or later, unless `repeat` is given: a repeating countdown picks up at its current round. |
| `start` | No | Start date (`YYYY-MM-DD` or ISO-8601). Defaults to today. Must not be after `date`. |
| `since` | For a count-up | The day it started: today or earlier. Same as `countsUp=1` with `start` (or `date`). Cannot be combined with `repeat` or `period`. |
| `countsUp` | No | `1` (or `true`) makes a count-up from `start` (or `date`). |
| `period` | No | `year`, `quarter`, `month` or `week`. The dates come from the calendar, so `date`, `start` and `repeat` are not needed. |
| `repeat` | No | `weekly`, `monthly`, or `yearly`. Countdowns only. |
| `colour` (or `color`) | No | Stock colour name (`Marigold`, `Tangerine`, `Vermilion`, `Fuchsia`, `Plum`, `Cobalt`, `Spruce`, `Ink`, `Fog`) or hex without `#` (`12735F`) or with `%23` (`%2312735F`). |
| `symbol` | No | Any valid macOS SF Symbol name (e.g. `airplane`, `sparkles`, `gift.fill`, `graduationcap.fill`, `banknote.fill`, `calendar`, `flag.checkered`). Defaults to `flag.checkered`. |
| `style` | No | `bar` (`Slats`), `dots` (`Grid`), `tally` (`Tally`), `gradient` (`Fill`), `ring` (`Dial`), or `number` (`Numeral`). Defaults to the style chosen in Settings. |
| `pin` | No | `1` (or `true`) pins the event to the Wall widget, after the events pinned already. |

Invalid input is rejected without adding an event and reported in a banner inside Dayslats.

## 2. Editing `events.json` directly

File location:

```text
~/Library/Application Support/Dayslats/events.json
```

The file is a JSON array of event objects. While Dayslats is running, it watches both the file and its parent folder, merges outside changes without discarding unsaved in-app edits, and reloads all desktop widgets. Write atomically (write a temp file in the same folder and rename it over `events.json`).

### Event JSON schema

A countdown:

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
  "pinOrder": 1,
  "recurrence": { "every": 1, "unit": "year" }
}
```

A count-up that has started over twice, and a countdown that follows the
calendar:

```json
[
  {
    "id": "2F1C2C1E-6C47-4E43-9E0E-1B4D7A0C9F11",
    "title": "Smoke-free",
    "start": "2026-10-05",
    "end": "2026-10-05",
    "countsUp": true,
    "runs": [
      { "start": "2026-01-01T00:00:00Z", "end": "2026-03-01T00:00:00Z", "days": 59 },
      { "start": "2026-03-01T00:00:00Z", "end": "2026-10-05T00:00:00Z", "days": 218 }
    ]
  },
  {
    "id": "7A0E5B0C-3D21-4F1E-8C55-0F9E2A6B4D37",
    "title": "",
    "start": "2027-01-01",
    "end": "2027-12-31",
    "period": "year",
    "recurrence": { "every": 1, "unit": "year" }
  }
]
```

- **Required:** `title` (string; may be `""` for an event with a `period`)
  and `end` (`YYYY-MM-DD` or ISO-8601 string). For a count-up, `start`
  alone is enough.
- **Optional (defaults applied when omitted):**
  - `id`: UUID string. If omitted, Dayslats generates one and writes it back.
  - `start`: `YYYY-MM-DD` or ISO-8601 string. Defaults to today; for a
    count-up, the day it started (today or earlier).
  - `style`: `"bar"` (default), `"dots"`, `"tally"`, `"gradient"`, `"ring"`, or `"number"` (labels `"Slats"`, `"Grid"`, `"Tally"`, `"Fill"`, `"Dial"`, `"Numeral"` are also accepted).
  - `colorHex`: `"#RRGGBB"` hex (defaults to `"#2346E8"`) or a stock colour name (`Marigold` `#F5B700`, `Tangerine` `#F27B21`, `Vermilion` `#E23D28`, `Fuchsia` `#D43A8C`, `Plum` `#6B3FA0`, `Cobalt` `#2346E8`, `Spruce` `#12735F`, `Ink` `#17171C`, `Fog` `#E3E6EA`).
  - `symbol`: SF Symbol name. Defaults to `"flag.checkered"`.
  - `slot`: integer `1`–`4`: the Slot widget that shows the event. One event per slot.
  - `pinOrder`: integer. Pins the event to the Wall widget; lower numbers come first.
  - `recurrence`: `{"every": 1, "unit": "day"|"week"|"month"|"year"}` (`every` defaults to `1`; the app offers every 2 days at the shortest) or `"weekly"|"monthly"|"yearly"`. Ignored on a count-up.
  - `countsUp`: `true` for a count-up: it counts the days since `start` and never ends. Dayslats writes `end` equal to `start` for one.
  - `runs`: for a count-up, its past runs, oldest first: objects with `start`, `end` (dates) and `days` (integer). Dayslats keeps the last 100.
  - `period`: `"year"`, `"quarter"`, `"month"` or `"week"`: the event follows that stretch of the calendar and its dates are set by it. Dayslats also writes the matching `recurrence` (`year`, 3 `month`s, `month`, `week`). Ignored on a count-up.
- Anything this version cannot read in an optional field (an unknown `period`, a malformed `recurrence` or past run, a `slot` outside `1`–`4`) is dropped and the event is kept; a `symbol`, `style` or `colorHex` of the wrong type falls back to its default. For a count-up, `"end": null` counts as no `end`. Malformed entries in the array (no `title`, no readable `end`) are skipped individually and reported once in a quiet banner rather than emptying the list. Dayslats writes them back unchanged, after the events, every time it saves.
- Dayslats writes every date as an ISO-8601 timestamp and the keys in alphabetical order.

### One-line shell example (no `osascript`)

```sh
python3 -c 'import json,os,uuid; p=os.path.expanduser("~/Library/Application Support/Dayslats/events.json"); os.makedirs(os.path.dirname(p),exist_ok=True); e=json.load(open(p)) if os.path.exists(p) else []; e.append({"id":str(uuid.uuid4()).upper(),"title":"Flight to Tokyo","end":"2026-12-23","symbol":"airplane","colorHex":"#12735F","style":"gradient"}); t=p+".tmp"; f=open(t,"w"); json.dump(e,f,indent=2); f.close(); os.replace(t,p)'
```

## Development and testing

- Never read or write the real `~/Library/Application Support/Dayslats/events.json` during development or tests. Set `DAYSLATS_EVENTS_FILE=/path/to/tmp/events.json` (honoured only by the app, never by the sandboxed widget).
- Build with `./build.sh` (do not run `./build.sh install` automatically).
- Run `scripts/test-outside-edits.sh` to verify file watching, forgiving decoding, merging and URL handling headlessly without taking focus.
