#!/bin/bash
# Tests forgiving JSON reading, outside file watching (in-place and atomic
# rename), 3-way merging with unsaved edits, self-save loop avoidance, and
# dayslats://add URL handling against a temporary events file.
#
# Shows no window, takes no focus, and never touches
# ~/Library/Application Support/Dayslats/events.json.
#
# Usage:
#   scripts/test-outside-edits.sh [--no-build]
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "${1:-}" != "--no-build" ]; then
  ./build.sh
fi

BIN="$PWD/build/Dayslats.app/Contents/MacOS/Dayslats"
if [ ! -x "$BIN" ]; then
  echo "error: $BIN not found; run ./build.sh first" >&2
  exit 1
fi

front_app() {
  lsappinfo front 2>/dev/null || echo "unknown"
}

FRONT_BEFORE="$(front_app)"
echo "lsappinfo front (before): $FRONT_BEFORE"

TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/dayslats-outside-edits.XXXXXX")"
trap 'rm -rf "$TMPDIR"' EXIT

python3 - "$BIN" "$TMPDIR" "$FRONT_BEFORE" <<'PY'
import json
import os
import subprocess
import sys
import time
import uuid

bin_path, tmpdir, front_before = sys.argv[1], sys.argv[2], sys.argv[3]
events_file = os.path.join(tmpdir, "events.json")

def front_app():
    out = subprocess.check_output(["lsappinfo", "front"], text=True).strip()
    return out

def check_no_focus_stolen(stage):
    cur = front_app()
    print(f"lsappinfo front ({stage}): {cur}")
    # Also verify no Dayslats process became frontmost
    info = subprocess.check_output(["lsappinfo", "info", "-only", "name", cur], text=True).strip()
    assert "Dayslats" not in info, f"Dayslats stole focus at {stage}: {info}"

class Driver:
    def __init__(self, path):
        env = os.environ.copy()
        env["DAYSLATS_EVENTS_FILE"] = path
        self.proc = subprocess.Popen(
            [bin_path, "--headless-test"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
            env=env,
        )
        self.ready = self._read()
        assert self.ready["tag"] == "READY", f"Expected READY, got {self.ready}"

    def _read(self):
        line = self.proc.stdout.readline()
        if not line:
            err = self.proc.stderr.read()
            raise RuntimeError(f"App exited unexpectedly. stderr={err!r}")
        return json.loads(line)

    def send(self, cmd):
        self.proc.stdin.write(cmd + "\n")
        self.proc.stdin.flush()
        return self._read()

    def close(self):
        try:
            self.proc.stdin.write("QUIT\n")
            self.proc.stdin.flush()
            self.proc.wait(timeout=5)
        except Exception:
            self.proc.kill()
            self.proc.wait()

def atomic_write(path, content):
    tmp = path + ".tmp." + str(uuid.uuid4())
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(content)
    os.replace(tmp, path)

def inplace_write(path, content):
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

# 1. Safety guard: --headless-test refuses to run without DAYSLATS_EVENTS_FILE.
print("Test 1: safety guard without DAYSLATS_EVENTS_FILE...")
clean_env = {k: v for k, v in os.environ.items() if k not in ("DAYSLATS_EVENTS_FILE", "DAYSLATS_EVENTS")}
res = subprocess.run([bin_path, "--headless-test"], env=clean_env, capture_output=True, text=True)
assert res.returncode != 0, "Expected non-zero exit when DAYSLATS_EVENTS_FILE is unset"
print("  PASS")

# 2. Forgiving read on launch: minimal event + v1.2.0 event + malformed event.
print("Test 2: forgiving read, defaults, skipped banner once, skipped entry kept as it was...")
v12_id = str(uuid.uuid4()).upper()
initial_payload = json.dumps([
    {"title": "Flight to Tokyo", "end": "2026-12-23"},
    {
        "id": v12_id,
        "title": "New Year 2027",
        "symbol": "sparkles",
        "start": "2026-01-01T00:00:00Z",
        "end": "2027-01-01T00:00:00Z",
        "style": "bar",
        "colorHex": "#2346E8",
        "slot": 1,
    },
    {"title": "Broken entry", "end": "not-a-date"},
], indent=2)
atomic_write(events_file, initial_payload)

drv = Driver(events_file)
try:
    check_no_focus_stolen("during-launch")
    st = drv.ready
    assert len(st["events"]) == 2, f"Expected 2 valid events, got {st['events']}"
    flight = next(e for e in st["events"] if e["title"] == "Flight to Tokyo")
    assert flight["symbol"] == "flag.checkered"
    assert flight["style"] == "bar"
    assert flight["colorHex"] == "#2346E8"
    uuid.UUID(flight["id"])  # valid UUID generated
    assert st.get("notice") == "skipped:1", f"Expected skipped:1 notice, got {st.get('notice')}"
    # The id given to the event that had none is written back, and the
    # entry that could not be read stays in the file exactly as it was.
    broken_raw = '{\n    "title": "Broken entry",\n    "end": "not-a-date"\n  }'
    assert broken_raw in initial_payload
    with open(events_file, "r", encoding="utf-8") as f:
        text = f.read()
    on_disk = json.loads(text)
    assert len(on_disk) == 3, f"Expected 2 events and the skipped entry on disk, got {on_disk}"
    assert broken_raw in text, f"Skipped entry not kept verbatim: {text}"
    assert on_disk[-1] == {"title": "Broken entry", "end": "not-a-date"}
    assert next(e for e in on_disk if e.get("title") == "Flight to Tokyo")["id"] == flight["id"], "Filled id not written back"
    # Dismiss notice -> must stay dismissed when file does not change
    st = drv.send("DISMISS_NOTICE")
    assert st.get("notice") is None
    st = drv.send("WAIT 300")
    assert st.get("notice") is None
    print("  PASS")

    # 3. Atomic replace-by-rename with missing ID -> watcher detects, clears notice,
    # writes back generated UUID, and does NOT loop.
    print("Test 3: atomic rename, missing ID write-back, and no reload loop...")
    reloads_before = st["widgetReloads"]
    id_a = str(uuid.uuid4()).upper()
    atomic_write(events_file, json.dumps([
        {
            "id": id_a,
            "title": "Existing Event",
            "symbol": "star.fill",
            "start": "2026-12-01",
            "end": "2026-12-30",
            "style": "bar",
            "colorHex": "#2346E8",
        },
        {
            "title": "Rent",
            "end": "2027-01-01",
            "recurrence": "monthly",
            "colorHex": "Spruce",
            "style": "Fill",
            "symbol": "banknote.fill",
        },
    ], indent=2))
    st = drv.send("WAIT 500")
    assert len(st["events"]) == 2, f"Expected 2 events after atomic rename, got {st['events']}"
    assert st.get("notice") is None, f"Expected skipped notice cleared, got {st.get('notice')}"
    rent = next(e for e in st["events"] if e["title"] == "Rent")
    assert rent["colorHex"] == "#12735F", f"Expected Spruce hex, got {rent['colorHex']}"
    assert rent["style"] == "gradient", f"Expected gradient for Fill, got {rent['style']}"
    assert rent["repeatPhrase"] == "monthly", f"Expected monthly repeat, got {rent['repeatPhrase']}"
    assert st["widgetReloads"] == reloads_before + 1, (
        f"Expected exactly 1 widget reload after missing-ID write-back, got {st['widgetReloads']} vs {reloads_before}"
    )
    # Generated UUID must now be persisted on disk
    with open(events_file, "r", encoding="utf-8") as f:
        disk_data = json.load(f)
    assert len(disk_data) == 2 and all("id" in item and uuid.UUID(item["id"]) for item in disk_data)
    # Wait longer to verify no self-save reload loop
    reloads_after_writeback = st["widgetReloads"]
    st = drv.send("WAIT 600")
    assert st["widgetReloads"] == reloads_after_writeback, (
        f"Self-save triggered reload loop: {st['widgetReloads']} != {reloads_after_writeback}"
    )
    print("  PASS")

    # 4. In-place overwrite, second atomic rename (proving re-attach), and app save without loop.
    print("Test 4: in-place overwrite, chained atomic renames, and app save without loop...")
    reloads_before = st["widgetReloads"]
    disk_data.append({
        "id": str(uuid.uuid4()).upper(),
        "title": "In-Place Added",
        "symbol": "calendar",
        "start": "2026-12-10",
        "end": "2026-12-28",
        "style": "dots",
        "colorHex": "#F27B21",
    })
    inplace_write(events_file, json.dumps(disk_data, indent=2))
    st = drv.send("WAIT 450")
    assert any(e["title"] == "In-Place Added" for e in st["events"]), f"Missed in-place write: {st['events']}"
    assert st["widgetReloads"] == reloads_before + 1

    reloads_before = st["widgetReloads"]
    disk_data.append({
        "id": str(uuid.uuid4()).upper(),
        "title": "Atomic Added 1",
        "symbol": "airplane",
        "start": "2026-12-10",
        "end": "2026-12-29",
        "style": "ring",
        "colorHex": "#6B3FA0",
    })
    atomic_write(events_file, json.dumps(disk_data, indent=2))
    st = drv.send("WAIT 450")
    assert any(e["title"] == "Atomic Added 1" for e in st["events"]), "Missed 1st atomic rename"
    assert st["widgetReloads"] == reloads_before + 1

    reloads_before = st["widgetReloads"]
    disk_data[-1]["title"] = "Atomic Renamed 2"
    atomic_write(events_file, json.dumps(disk_data, indent=2))
    st = drv.send("WAIT 450")
    assert any(e["title"] == "Atomic Renamed 2" for e in st["events"]), "Missed 2nd atomic rename (re-attach failed)"
    assert st["widgetReloads"] == reloads_before + 1

    # App-initiated save must NOT loop
    reloads_before = st["widgetReloads"]
    drv.send("EDIT 0 App Edited Title")
    st = drv.send("SAVE")
    assert st["widgetReloads"] == reloads_before + 1
    st = drv.send("WAIT 600")
    assert st["widgetReloads"] == reloads_before + 1, "App save triggered a reload loop!"
    print("  PASS")

    # 5. 3-way merge without losing unsaved in-app edits.
    print("Test 5: 3-way merge preserves unsaved in-app edits alongside outside changes...")
    with open(events_file, "r", encoding="utf-8") as f:
        disk_before_merge = json.load(f)
    # User starts editing event 0 in-app (stays unsaved during 1.2s debounce).
    st = drv.send("EDIT 0 Unsaved Local Title")
    assert st["unsaved"] is True
    # Outside tool edits event 1 and adds a new event via atomic rename.
    disk_before_merge[1]["title"] = "Rent Edited Outside"
    disk_before_merge.append({
        "id": str(uuid.uuid4()).upper(),
        "title": "Outside Flight",
        "symbol": "airplane",
        "start": "2026-12-15",
        "end": "2026-12-23",
        "style": "bar",
        "colorHex": "#12735F",
    })
    atomic_write(events_file, json.dumps(disk_before_merge, indent=2))
    # Wait for watcher (debounce 150ms), still before 1.2s app save debounce finishes.
    st = drv.send("WAIT 400")
    titles = [e["title"] for e in st["events"]]
    assert "Unsaved Local Title" in titles, f"Lost unsaved local edit! titles={titles}"
    assert "Rent Edited Outside" in titles, f"Lost outside edit on untouched event! titles={titles}"
    assert "Outside Flight" in titles, f"Lost outside added event! titles={titles}"
    # Wait for debounced save to flush merged state to disk.
    st = drv.send("WAIT 1200")
    assert st["unsaved"] is False, "Expected debounced save to finish"
    with open(events_file, "r", encoding="utf-8") as f:
        disk_titles = [e["title"] for e in json.load(f)]
    assert "Unsaved Local Title" in disk_titles
    assert "Rent Edited Outside" in disk_titles
    assert "Outside Flight" in disk_titles
    print("  PASS")

    # 6. dayslats://add valid URLs.
    print("Test 6: dayslats://add valid URLs (selects, saves, reloads widgets)...")
    reloads_before = st["widgetReloads"]
    st = drv.send(
        "URL dayslats://add?title=Flight+to+Lisbon&date=2099-12-23&start=2026-12-01"
        "&repeat=yearly&colour=Spruce&symbol=airplane&style=gradient"
    )
    assert st.get("notice") is None, f"Unexpected notice: {st.get('notice')}"
    assert st["unsaved"] is False, "URL add should save immediately"
    assert st["widgetReloads"] == reloads_before + 1
    lisbon = next(e for e in st["events"] if e["title"] == "Flight to Lisbon")
    assert st["selection"] == lisbon["id"], "Newly added event must be selected"
    assert lisbon["colorHex"] == "#12735F"
    assert lisbon["symbol"] == "airplane"
    assert lisbon["style"] == "gradient"
    assert lisbon["repeatPhrase"] == "yearly"

    # Unencoded #hex and display style name "Dial"
    st = drv.send("URL dayslats://add?title=Hex%20Test&date=2099-12-25&colour=#F27B21&symbol=sparkles&style=Dial")
    hex_ev = next(e for e in st["events"] if e["title"] == "Hex Test")
    assert hex_ev["colorHex"] == "#F27B21"
    assert hex_ev["style"] == "ring"
    assert st["selection"] == hex_ev["id"]

    # Encoded %2B preserved while + becomes space
    st = drv.send("URL dayslats://add?title=C%2B%2B+Exam&date=2099-12-28&colour=%23D43A8C&repeat=weekly")
    cpp_ev = next(e for e in st["events"] if e["title"] == "C++ Exam")
    assert cpp_ev["colorHex"] == "#D43A8C"
    assert cpp_ev["repeatPhrase"] == "weekly"
    print("  PASS")

    # 7. dayslats://add invalid URLs reject cleanly and show problem.
    print("Test 7: dayslats://add invalid URLs report problem without adding garbage...")
    count_before = len(st["events"])
    bad_urls = [
        "dayslats://add?date=2099-12-23",
        "dayslats://add?title=No+Date",
        "dayslats://add?title=Bad+Date&date=2026-02-30",
        "dayslats://add?title=Backwards&start=2099-12-30&date=2099-12-23",
        "dayslats://add?title=Bad+Repeat&date=2099-12-23&repeat=hourly",
        "dayslats://add?title=Bad+Colour&date=2099-12-23&colour=octarine",
        "dayslats://add?title=Bad+Symbol&date=2099-12-23&symbol=definitely.not.an.sf.symbol",
        "dayslats://add?title=Bad+Style&date=2099-12-23&style=neon",
        "dayslats://add?title=Gone+by&date=2020-01-01",
    ]
    for url in bad_urls:
        st = drv.send(f"URL {url}")
        assert len(st["events"]) == count_before, f"Bad URL added an event: {url}"
        assert st.get("notice") and st["notice"].startswith("invalidLink:"), (
            f"Expected invalidLink notice for {url}, got {st.get('notice')}"
        )
    # A day gone by is fine for one that repeats: it starts no later than it ends.
    st = drv.send("URL dayslats://add?title=Old+rent&date=2020-01-01&repeat=monthly")
    old_rent = next(e for e in st["events"] if e["title"] == "Old rent")
    assert old_rent["start"] <= old_rent["end"], f"Start after end: {old_rent}"
    st = drv.send(f"DELETE_LOCAL {[e['id'] for e in st['events']].index(old_rent['id'])}")
    print("  PASS")

    # 8. Existing dayslats://event/<id> link still selects event.
    print("Test 8: dayslats://event/<id> selection still works...")
    target_id = st["events"][0]["id"]
    st = drv.send(f"URL dayslats://event/{target_id}")
    assert st["selection"] == target_id
    print("  PASS")

    # 9. Outside edit with broken JSON keeps current list and reports once; fixing clears notice.
    print("Test 9: broken outside JSON keeps events and recovers when fixed...")
    count_before = len(st["events"])
    atomic_write(events_file, "{not valid json")
    st = drv.send("WAIT 600")
    assert len(st["events"]) == count_before, "Broken outside edit wiped in-memory events!"
    assert st.get("notice") == "unreadableUpdate", f"Expected unreadableUpdate, got {st.get('notice')}"
    # Fix file with fractional-second ISO-8601 and recurrence omitting `every`.
    fixed_id = str(uuid.uuid4()).upper()
    atomic_write(events_file, json.dumps([
        {
            "id": fixed_id,
            "title": "Recovered Sprint",
            "end": "2026-12-24T00:00:00.000Z",
            "recurrence": {"unit": "week"},
        }
    ], indent=2))
    st = drv.send("WAIT 500")
    assert st.get("notice") is None, f"Expected unreadableUpdate cleared, got {st.get('notice')}"
    assert len(st["events"]) == 1 and st["events"][0]["title"] == "Recovered Sprint"
    assert st["events"][0]["repeatPhrase"] == "weekly"
    print("  PASS")

    # 10. Local delete + outside add merge preserves both.
    print("Test 10: local delete + outside add merge preserves both...")
    st = drv.send("DELETE_LOCAL 0")
    assert st["unsaved"] is True and len(st["events"]) == 0
    added_id = str(uuid.uuid4()).upper()
    atomic_write(events_file, json.dumps([
        {"id": fixed_id, "title": "Recovered Sprint", "end": "2026-12-24"},
        {"id": added_id, "title": "Outside Addition", "end": "2026-12-30"},
    ], indent=2))
    st = drv.send("WAIT 400")
    assert [e["title"] for e in st["events"]] == ["Outside Addition"], f"Unexpected merge result: {st['events']}"
    st = drv.send("WAIT 1200")
    assert st["unsaved"] is False
    with open(events_file, "r", encoding="utf-8") as f:
        assert [e["title"] for e in json.load(f)] == ["Outside Addition"]
    print("  PASS")

    check_no_focus_stolen("during-end")
finally:
    drv.close()

# 11. Never rewrite file just because it was read (when all IDs are present).
print("Test 11: clean file with IDs is never rewritten on read...")
clean_file = os.path.join(tmpdir, "clean.json")
clean_text = json.dumps([
    {
        "id": str(uuid.uuid4()).upper(),
        "title": "Untouched",
        "end": "2026-12-31",
    }
], indent=2)
atomic_write(clean_file, clean_text)
mtime_before = os.stat(clean_file).st_mtime_ns
drv2 = Driver(clean_file)
try:
    drv2.send("WAIT 400")
finally:
    drv2.close()
assert os.stat(clean_file).st_mtime_ns == mtime_before, "Clean file mtime changed on read!"
with open(clean_file, "r", encoding="utf-8") as f:
    assert f.read() == clean_text, "Clean file content changed on read!"
print("  PASS")

# 12. The fields added in 1.3: count-ups, past runs, pins and periods are
# read from the file, kept when the app writes it back, and can be asked for
# by link.
print("Test 12: count-ups, runs, pins and periods from the file and by link...")
fields_file = os.path.join(tmpdir, "fields.json")
up_id = str(uuid.uuid4()).upper()
atomic_write(fields_file, json.dumps([
    {
        "id": up_id,
        "title": "Smoke-free",
        "start": "2026-08-01",
        "countsUp": True,
        "pinOrder": 1,
        "recurrence": "monthly",
        "period": "year",
        "runs": [
            {"start": "2026-01-01T00:00:00Z", "end": "2026-03-01T00:00:00Z", "days": 59},
            {"start": "last spring", "end": "2026-03-01T00:00:00Z", "days": "many"},
            {"start": "2026-03-01T00:00:00Z", "end": "2026-08-01T00:00:00Z", "days": 153},
        ],
    },
    {"id": str(uuid.uuid4()).upper(), "title": "", "end": "2026-12-31", "period": "month",
     "recurrence": {"every": 1, "unit": "month"}},
    {"id": str(uuid.uuid4()).upper(), "title": "Odd runs", "start": "2026-10-01", "countsUp": True,
     "runs": "not a list", "period": "decade"},
    {"id": str(uuid.uuid4()).upper(), "title": "Null end", "start": "2026-09-01", "end": None, "countsUp": True},
    {"id": str(uuid.uuid4()).upper(), "title": "Odd look", "end": "2027-06-01",
     "symbol": 12, "style": ["bar"], "colorHex": False},
], indent=2))
drv3 = Driver(fields_file)
try:
    st = drv3.ready
    assert len(st["events"]) == 5, f"Expected 5 events, got {st['events']}"
    null_end = next(e for e in st["events"] if e["title"] == "Null end")
    assert null_end["countsUp"] is True and null_end["end"] == null_end["start"], f"Null end not taken as none: {null_end}"
    odd_look = next(e for e in st["events"] if e["title"] == "Odd look")
    assert (odd_look["symbol"], odd_look["style"], odd_look["colorHex"]) == ("flag.checkered", "bar", "#2346E8"), f"Wrong-typed fields did not fall back: {odd_look}"
    up = next(e for e in st["events"] if e["id"] == up_id)
    assert up["countsUp"] is True and up.get("pinOrder") == 1 and up["runs"] == 2, f"Count-up fields lost, or one bad run took the rest: {up}"
    assert up.get("period") is None and up.get("repeatPhrase") is None, f"Count-up kept a period or repeat: {up}"
    assert up["end"] == up["start"], f"Count-up without end should end on its start: {up}"
    month = next(e for e in st["events"] if e.get("period") == "month")
    assert month["countsUp"] is False
    odd = next(e for e in st["events"] if e["title"] == "Odd runs")
    assert odd["runs"] == 0 and odd.get("period") is None and odd["countsUp"] is True, f"Unreadable fields not dropped: {odd}"

    st = drv3.send("URL dayslats://add?title=New+job&since=2026-09-01&style=tally&pin=1")
    job = next(e for e in st["events"] if e["title"] == "New job")
    assert job["countsUp"] is True and job["style"] == "tally", f"since= count-up wrong: {job}"
    assert job.get("pinOrder") == 2, f"Expected pinned after the existing pin, got {job['pinOrder']}"
    st = drv3.send("URL dayslats://add?title=Gym&countsUp=1&start=2026-11-01")
    assert next(e for e in st["events"] if e["title"] == "Gym")["countsUp"] is True
    st = drv3.send("URL dayslats://add?period=quarter")
    quarter = next(e for e in st["events"] if e.get("period") == "quarter")
    assert quarter["title"] == "" and quarter.get("repeatPhrase") is not None, f"period= add wrong: {quarter}"
    count_before = len(st["events"])
    for url in [
        "dayslats://add?title=Future&since=2999-01-01",
        "dayslats://add?title=Both&since=2026-01-01&period=year",
        "dayslats://add?title=Repeat+up&since=2026-01-01&repeat=weekly",
        "dayslats://add?period=decade",
    ]:
        st = drv3.send(f"URL {url}")
        assert len(st["events"]) == count_before, f"Bad URL added an event: {url}"
        assert (st.get("notice") or "").startswith("invalidLink:"), f"Expected invalidLink for {url}, got {st.get('notice')}"

    # Every field survives the app writing the file.
    drv3.send("EDIT 1 Renamed")
    st = drv3.send("SAVE")
    with open(fields_file, "r", encoding="utf-8") as f:
        saved = {e["id"]: e for e in json.load(f)}
    assert saved[up_id]["countsUp"] is True and saved[up_id]["pinOrder"] == 1
    assert len(saved[up_id]["runs"]) == 2, f"Runs not written back: {saved[up_id]}"
    assert any(e.get("period") == "quarter" for e in saved.values()), "Period not written back"
    assert any(e.get("pinOrder") == 2 for e in saved.values()), "Pin from link not written back"
finally:
    drv3.close()
print("  PASS")

# 13. An entry that cannot be read survives every save: an edit, a link,
# and a second launch, and the ids given meanwhile stay the same, so no
# event comes back twice.
print("Test 13: a skipped entry survives edits, links and relaunch...")
kept_file = os.path.join(tmpdir, "kept.json")
bad_entry = {"title": "Half typed", "end": "2027-02-3"}
atomic_write(kept_file, json.dumps([
    {"title": "No id yet", "end": "2027-03-01"},
    bad_entry,
], indent=2))
bad_raw = json.dumps([bad_entry], indent=2)[4:-2]
drv4 = Driver(kept_file)
try:
    st = drv4.ready
    assert len(st["events"]) == 1 and st.get("notice") == "skipped:1", f"Unexpected start: {st}"
    first_id = st["events"][0]["id"]
    drv4.send("EDIT 0 Renamed")
    drv4.send("SAVE")
    with open(kept_file, "r", encoding="utf-8") as f:
        text = f.read()
    assert bad_raw in text, f"Skipped entry lost on save after an edit: {text}"
    st = drv4.send("URL dayslats://add?title=Linked&date=2099-01-01")
    assert len(st["events"]) == 2, f"Link did not add: {st['events']}"
    with open(kept_file, "r", encoding="utf-8") as f:
        text = f.read()
    saved = json.loads(text)
    assert bad_raw in text and saved[-1] == bad_entry, f"Skipped entry lost on add link: {text}"
    assert {e.get("title") for e in saved[:-1]} == {"Renamed", "Linked"}, f"Events not saved: {saved}"
finally:
    drv4.close()
drv4 = Driver(kept_file)
try:
    st = drv4.ready
    assert len(st["events"]) == 2, f"Events doubled or lost on relaunch: {st['events']}"
    assert next(e for e in st["events"] if e["title"] == "Renamed")["id"] == first_id, "Id changed between launches"
    assert st.get("notice") == "skipped:1", f"Skipped entry not found again: {st.get('notice')}"
finally:
    drv4.close()
print("  PASS")

# 14. A save while an outside write has not been reported yet takes that
# write in first rather than writing over it.
print("Test 14: a save merges an outside write the watcher has not reported...")
race_file = os.path.join(tmpdir, "race.json")
id_a = str(uuid.uuid4()).upper()
id_b = str(uuid.uuid4()).upper()
event_a = {"id": id_a, "title": "Mine", "end": "2027-04-01"}
atomic_write(race_file, json.dumps([event_a], indent=2))
drv5 = Driver(race_file)
try:
    drv5.send("MUTE_WATCHER")
    drv5.send("EDIT 0 Mine, renamed")
    atomic_write(race_file, json.dumps([event_a, {"id": id_b, "title": "Theirs", "end": "2027-05-01"}], indent=2))
    st = drv5.send("SAVE")
    titles = {e["title"] for e in st["events"]}
    assert titles == {"Mine, renamed", "Theirs"}, f"Outside write not merged before the save: {titles}"
    with open(race_file, "r", encoding="utf-8") as f:
        saved = {e["id"]: e["title"] for e in json.load(f)}
    assert saved == {id_a: "Mine, renamed", id_b: "Theirs"}, f"Save wrote over the outside change: {saved}"
    drv5.send("UNMUTE_WATCHER")
finally:
    drv5.close()
print("  PASS")

# 15. A pin number as large as can be written does not overflow when
# another event is pinned after it: the pins are numbered 1 to N again.
print("Test 15: pinning after the largest pin number there is...")
pins_file = os.path.join(tmpdir, "pins.json")
big_id = str(uuid.uuid4()).upper()
atomic_write(pins_file, json.dumps([
    {"id": big_id, "title": "Pinned far out", "end": "2099-01-01", "pinOrder": 9223372036854775807},
], indent=2))
drv6 = Driver(pins_file)
try:
    st = drv6.send("URL dayslats://add?title=Pinned+next&date=2099-02-01&pin=1")
    orders = {e["title"]: e.get("pinOrder") for e in st["events"]}
    assert orders == {"Pinned far out": 1, "Pinned next": 2}, f"Pins not renumbered: {orders}"
finally:
    drv6.close()
print("  PASS")

# 16. An event edited in the window while an outside write broke its entry
# is written once: the window's copy, not also the broken one kept beside
# it under the same id. A save over a file that could not be read takes
# down the banner that said so.
print("Test 16: one entry per id, and no stale banner after a save...")
dup_file = os.path.join(tmpdir, "dup.json")
id_d = str(uuid.uuid4()).upper()
atomic_write(dup_file, json.dumps([{"id": id_d, "title": "Mine", "end": "2099-04-01"}], indent=2))
drv7 = Driver(dup_file)
try:
    drv7.send("MUTE_WATCHER")
    drv7.send("EDIT 0 Mine, edited")
    atomic_write(dup_file, json.dumps([{"id": id_d, "title": "Mine", "end": "2099-04-0"}], indent=2))
    st = drv7.send("SAVE")
    with open(dup_file, "r", encoding="utf-8") as f:
        saved = json.load(f)
    assert [(e.get("id"), e.get("title")) for e in saved] == [(id_d, "Mine, edited")], f"Id written twice or edit lost: {saved}"
    assert st.get("notice") is None, f"Banner for an entry no longer kept: {st.get('notice')}"
    drv7.send("UNMUTE_WATCHER")
    atomic_write(dup_file, '[{"title": "Half')
    st = drv7.send("WAIT 1000")
    assert st.get("notice") == "unreadableUpdate", f"Broken file not reported: {st.get('notice')}"
    drv7.send("EDIT 0 Saved over")
    st = drv7.send("SAVE")
    assert st.get("notice") is None and not st["unsaved"], f"Banner stayed after the save: {st}"
    with open(dup_file, "r", encoding="utf-8") as f:
        assert [e["title"] for e in json.load(f)] == ["Saved over"], "Save over the broken file failed"
    assert any(n.startswith("events-unreadable-") for n in os.listdir(tmpdir)), "Broken file not kept beside it"
finally:
    drv7.close()
print("  PASS")

# 17. A broken file that cannot be copied aside, in a folder that takes no
# new file, is not saved over, and the window says changes are not saved.
print("Test 17: no silent stop when the broken file cannot be kept...")
ro_dir = os.path.join(tmpdir, "readonly")
os.makedirs(ro_dir)
ro_file = os.path.join(ro_dir, "events.json")
atomic_write(ro_file, json.dumps([{"title": "Stuck", "end": "2099-04-01"}], indent=2))
drv8 = Driver(ro_file)
try:
    drv8.send("SAVE")
    atomic_write(ro_file, '[{"title": "Half')
    st = drv8.send("WAIT 1000")
    assert st.get("notice") == "unreadableUpdate", f"Broken file not reported: {st.get('notice')}"
    os.chmod(ro_dir, 0o555)
    drv8.send("EDIT 0 Not lost")
    st = drv8.send("SAVE")
    assert st.get("notSaving") == "fileKept" and st["unsaved"], f"Save stopped without a word: {st}"
    with open(ro_file, "r", encoding="utf-8") as f:
        assert f.read() == '[{"title": "Half', "Broken file written over"
finally:
    os.chmod(ro_dir, 0o755)
    drv8.close()
print("  PASS")

check_no_focus_stolen("after")
print("All outside-edits tests passed.")
PY
