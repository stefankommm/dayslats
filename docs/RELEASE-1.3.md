# Dayslats 1.3

## What is new

- **Home.** Dayslats opens on Home: the countdown that ends soonest as a
  poster, the year as a strip of slats with today marked and the days your
  countdowns end in their colours, every countdown on one timeline and your
  count-ups under it. **Ahead**, the timeline, looks 4 weeks, 3 months or a
  year ahead, with the coming rounds of repeating countdowns further along
  their lanes. **Home**, at the top of the sidebar (⌘T), brings it back. The
  timeline is also a widget, **Time ahead**, in medium and large.
- **A simpler studio.** An event opens on one large preview of its widget,
  with its slot under it, then its dates and how it repeats. Style, colour,
  icon and the preview size are under **Look**, which folds away and still
  shows what is chosen. Numbers everywhere are set in DIN and roll from one
  value to the next as they change.
- **Counting up.** Keep count of the days since something began: a new job,
  a last cigarette, the day you moved in. Choose **Count up from** at the top
  of the New Event sheet. A count-up never ends; its cards fill towards the
  next milestone, 10, 30, 50, 100 and 200 days and then every anniversary, and
  on the day itself it reads **100 days today**. Count-ups have a group of
  their own in the sidebar, **Counting up**, and **Counts** in the window
  turns a countdown into a count-up and back.
- **Starting over.** When a streak breaks, **Start Over…** (beside the start
  date, in the Event menu with ⇧⌘R, or on the row) saves the run that ended
  and counts again from the day you choose. **Past runs** draws the saved
  runs as slats with the best, the number of runs and the average, and the
  medium card says **Best run yet** once the current run is the longest.
- **Ready-made countdowns.** This year, quarter, month and week, the weekend,
  New Year, Christmas and other dates everyone has, and starters such as
  Birthday, Payday or New job that only need their date, each added in one
  click. In the New Event sheet, **Need an idea?** brings them up beside the
  form, and an empty list shows them in place of Home. The countdowns of time
  itself follow the calendar and never run out.
- **The Wall.** A widget of 2, 4 or 8 cards at once, with no slots to assign.
  Pin an event to the Wall from its menu in the sidebar or with the pin
  beside its name, and it comes first; the other cards go to the countdowns
  that end soonest.
- **Year in slats.** A widget of this whole year, in medium and large: a slat
  for each day and a column for each week, today the hollow slat under a
  caret, and the days your events end in their colours. The large one adds
  the months and the next four events.
- **Tally**, a sixth card style: one square for each day left, so ten days
  is ten squares. The squares shrink as the count grows, and when one square
  has to stand for several days a line under them says so. On a count-up they
  are the days to the next milestone.
- **After a countdown ends.** A finished countdown says what it was, such as
  **4 days · 31 Jan – 4 Feb**, and offers **Count again** (as long again from
  today, or to a date you pick), **Make it repeat** and **Delete**. The
  **Finished** group folds away, shows how many are in it, and has **Clear
  Finished…**, which Edit › Undo takes back in one step.
- **Edits from outside.** Dayslats watches `events.json` while it is open,
  also when another program replaces the file, and takes in what changed.
  Changes made in the window and not yet saved are kept. An entry it cannot
  read is left out and reported in a quiet banner, and the rest of the list
  loads; the entry stays in the file as it is, through every save.
- **Adding by link.** `dayslats://add?title=…&date=…` adds a countdown from a
  script, a shortcut or a coding agent, open or closed, without taking the
  keyboard. `since=` adds a count-up, `period=month` a countdown that follows
  the calendar, and `pin=1` pins it to the Wall. A link that cannot be used
  adds nothing and says why. [AGENTS.md](../AGENTS.md) has every parameter and
  the file format.

## Good to know

- Dayslats now always opens on Home, not on the event that was open last
  time. The first launch opens on Home with one example event, New Year.
- Dayslats still has four slot widgets. The **Widgets** list in the sidebar
  shows the slots in use and one spare, with a preview of Year in slats under
  them. Wall, Next up, All events, Time ahead and Year in slats need no slot.
- Next up still shows only countdowns; All events lists count-ups after them.
- A file saved by Dayslats 1.3 still opens in 1.2. There a count-up shows as a
  countdown that ended on its first day, an event that follows the calendar
  keeps the dates it was last saved with, a Tally card is drawn as Slats, and
  pins and past runs are ignored. Once 1.2 saves the file, though, what it
  cannot read is gone for good: a count-up is written back as a countdown
  that has ended, and its past runs, every pin and every `period` are
  dropped. Opening the file in 1.3 again does not bring them back. Dayslats
  keeps the last 100 runs of each count-up.
