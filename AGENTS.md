# Adding countdowns to Dayslats

Dayslats needs no MCP server or plug-in. Add a countdown either with the `dayslats://add` URL scheme (recommended: it works when the app is closed and reloads desktop widgets immediately) or by editing `events.json` directly.

## 1. URL scheme (recommended)

```text
dayslats://add?title=…&date=YYYY-MM-DD[&start=YYYY-MM-DD][&repeat=weekly|monthly|yearly][&colour=#hex|name][&symbol=…][&style=…]
```

Use `open -g` so macOS adds the event in the background without stealing focus, whether Dayslats is running or closed:

```sh
open -g "dayslats://add?title=Flight%20to%20Tokyo&date=2026-12-23&colour=Spruce&symbol=airplane&style=gradient"
```

Parameters:

| Parameter | Required | Values |
| --- | --- | --- |
| `title` | Yes | Event name (`%20` or `+` for spaces; encode literal `+` as `%2B`). |
| `date` | Yes | End date: `YYYY-MM-DD` (local midnight) or ISO-8601 timestamp. |
| `start` | No | Start date (`YYYY-MM-DD` or ISO-8601). Defaults to today. Must not be after `date`. |
| `repeat` | No | `weekly`, `monthly`, or `yearly`. |
| `colour` (or `color`) | No | Stock colour name (`Marigold`, `Tangerine`, `Vermilion`, `Fuchsia`, `Plum`, `Cobalt`, `Spruce`, `Ink`, `Fog`) or hex without `#` (`12735F`) or with `%23` (`%2312735F`). |
| `symbol` | No | Any valid macOS SF Symbol name (e.g. `airplane`, `sparkles`, `gift.fill`, `graduationcap.fill`, `banknote.fill`, `calendar`, `flag.checkered`). Defaults to `flag.checkered`. |
| `style` | No | `bar` (`Slats`), `dots` (`Grid`), `gradient` (`Fill`), `ring` (`Dial`), or `number` (`Numeral`). |

Invalid input is rejected without adding an event and reported in a banner inside Dayslats.

## 2. Editing `events.json` directly

File location:

```text
~/Library/Application Support/Dayslats/events.json
```

The file is a JSON array of event objects. While Dayslats is running, it watches both the file and its parent folder, merges outside changes without discarding unsaved in-app edits, and reloads all desktop widgets. Write atomically (write a temp file in the same folder and rename it over `events.json`).

### Event JSON schema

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

- **Required:** `title` (string), `end` (`YYYY-MM-DD` or ISO-8601 string).
- **Optional (defaults applied when omitted):**
  - `id`: UUID string. If omitted, Dayslats generates one and writes it back.
  - `start`: `YYYY-MM-DD` or ISO-8601 string. Defaults to today.
  - `style`: `"bar"` (default), `"dots"`, `"gradient"`, `"ring"`, or `"number"` (labels `"Slats"`, `"Grid"`, `"Fill"`, `"Dial"`, `"Numeral"` are also accepted).
  - `colorHex`: `"#RRGGBB"` hex (defaults to `"#2346E8"`) or a stock colour name (`Marigold` `#F5B700`, `Tangerine` `#F27B21`, `Vermilion` `#E23D28`, `Fuchsia` `#D43A8C`, `Plum` `#6B3FA0`, `Cobalt` `#2346E8`, `Spruce` `#12735F`, `Ink` `#17171C`, `Fog` `#E3E6EA`).
  - `symbol`: SF Symbol name. Defaults to `"flag.checkered"`.
  - `slot`: integer `1`–`4` (optional, pins to a Slot widget).
  - `recurrence`: `{"every": 1, "unit": "day"|"week"|"month"|"year"}` (`every` defaults to `1`; minimum `2` for `"day"`) or `"weekly"|"monthly"|"yearly"`.
- Malformed entries in the array are skipped individually and reported once in a quiet banner rather than emptying the list.

### One-line shell example (no `osascript`)

```sh
python3 -c 'import json,os,uuid; p=os.path.expanduser("~/Library/Application Support/Dayslats/events.json"); os.makedirs(os.path.dirname(p),exist_ok=True); e=json.load(open(p)) if os.path.exists(p) else []; e.append({"id":str(uuid.uuid4()).upper(),"title":"Flight to Tokyo","end":"2026-12-23","symbol":"airplane","colorHex":"#12735F","style":"gradient"}); t=p+".tmp"; f=open(t,"w"); json.dump(e,f,indent=2); f.close(); os.replace(t,p)'
```

## Development and testing

- Never read or write the real `~/Library/Application Support/Dayslats/events.json` during development or tests. Set `DAYSLATS_EVENTS_FILE=/path/to/tmp/events.json` (honoured only by the app, never by the sandboxed widget).
- Build with `./build.sh` (do not run `./build.sh install` automatically).
- Run `scripts/test-outside-edits.sh` to verify file watching, forgiving decoding, merging and URL handling headlessly without taking focus.
