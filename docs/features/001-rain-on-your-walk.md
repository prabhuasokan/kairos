# 001 · Rain, minute by minute (was: Rain on your walk)

**Status:** Building (first prototype on the iPhone 2026-11-18) · **Added:** 2026-11-17 · **Target:** a later version (1.2 or after) · **Size:** medium (a new extension target, no server)

## Prototype notes (2026-11-18)

**Direction changed after the first try: no walks.** What people do in the rain is theirs; Kairos
just says plainly what the rain is doing and when that changes. Everything below about walks,
verdicts like "Soaked in 3 minutes", walk setup and Earlier/Later buttons is superseded.

What the prototype does now:
- **Main screen:** a one-line strip, only when rain falls somewhere in the next hour, at Now, for
  whichever place you're looking at (current location or a painted place): "Pouring until 10:01 · Then drizzle, dry by 10:09." Dry hours look exactly as before.
- **The hour (tap the strip):** the same status in large type, the Dry to Pouring scale, sixty minute
  bars with a marker. Drag the marker to any minute: "At 10:05 · Drizzle until 10:09 · Then dry."
  Buttons: **Tell me when it's dry** and **Show on lock screen**.
- **Lock screen:** status, detail, the hour with a marker, and three buttons (2026-11-18):
  **Now** and **In 30 min** switch which moment the whole card shows (words, glass and colours;
  if it's dry by then the rain goes away and the card turns gold), and a reminder bell:
  **Eases 10:01** while it's raining hard (rings when it drops to drizzle or lighter) or
  **Stops 10:09** once it's light. Tap again to cancel. It goes stale when it's dry or the hour ends
  ("Dry since 10:09, as forecast"). iOS caps it at about 160 points tall.
- **Three hours on the lock screen (2026-11-18):** the first hour minute by minute (Apple's minute
  forecast only covers an hour), then two more hours from the hourly forecast. Bars cover 3 minutes
  each, with faint ticks at each hour. Changes past the first hour are only known to the hour, so they
  read "about 1:00" (or "~1:00" on buttons). The app's own hour view stays one hour, minute by minute.
- **When there's nothing to wait for** (rain with no easing or stop in the span), the reminder button
  is replaced by "No break for 3 hours" instead of disappearing.
- **Reminders you can trust (2026-11-18):** the reminder is a notification iOS holds, so it rings
  with Kairos killed (tested: set, killed the app, locked, it rang on time). The app reads it back
  from iOS rather than remembering it, so after a restart the sheet and the strip still show it
  (bell and time on the strip). It also shows while Kairos is open (iOS hides an app's own
  notifications in the foreground unless asked). Each fresh forecast moves a pending reminder to the
  new time; if the rain has already stopped, it rings right away. Debug staging for this:
  `-demoMinutes stopsSoon` (rain that stops in two minutes).
- **Limit:** with Kairos closed, nothing re-checks the forecast; the reminder rings at the time the
  last forecast gave. Opening Kairos corrects it. Re-checking while closed would need background
  refresh (unreliable timing) or a server.
- **A scale on the bars (2026-11-18):** in the opened hour view only (the strip and the lock screen
  stay clean): faint dashed lines at 0.5, 2.5 and 7.6 mm/hr (drizzle, rain, pouring), labelled in a
  narrow right-hand column; in/hr for imperial. The ? page has a "How hard is it raining?" section
  that explains mm/hr in everyday terms.
- **Dynamic Island:** rain glyph and "dry 10:09" (or what's falling).
- **Words:** `RainStatus` in `Shared/MinuteRain.swift`. A dry spell is at least 10 minutes (or dry to
  the end of the hour); a change only counts when it holds 3 minutes; with no dry spell it names the
  lightest minute. Notification permission is asked after the lock screen is first started.
- **WeatherKit's minute intensity arrives in its own "mm/h" speed unit.** Convert through metres per
  second (× 3,600,000), never through km/h. Live Sunnyvale data on 2026-11-18 peaked at 5.7 mm/h.
- Code: `Shared/` (rules, Live Activity state and intents, bars; in both targets), `KairosLive/`
  (the extension), `Feel/Views/RainCard.swift`. Debug staging:
  `-demoMinutes pourThenDry | drizzleAllHour | dryHour`.

## The lock-screen look: two styles to choose from (2026-11-18)

Both colour the card by the rain's intensity, so you can tell how hard it's raining before reading:
indigo for pouring, blue for rain, sky blue for drizzle, grey for mist, gold for dry. Every minute
bar takes the colour of its own minute, so a downpour that clears reads as indigo fading to gold.

![Style A: palette](images/001-style-a-palette.png)

![Style B: rendered glass](images/001-style-b-glass.png)

- **A · Palette:** a tinted card with a few drawn drops. Cleanest to read, quickest to build.
- **B · Rendered glass:** the same palette over rain on glass with city lights behind, rendered in
  Blender, one still per intensity (`images/glass/render_glass.py`; all five in
  `images/glass/contact.png`). Richer, about half a day more, and readability needs tuning on the phone.
- Neither can move: Live Activities are still pictures between updates. They can cross-fade when the
  rain changes and the card updates.
- **Decision (2026-11-18): Style B, built.** The five stills ship in `KairosLive/Assets.xcassets`
  as JPEGs (40 to 130 KB each). The palette lives in `RainPalette` (`Shared/RainBars.swift`) and
  colours the bars in the app too. On the dimmed always-on screen the card drops the photo and shows
  the plain deep colour. To re-render the glass: run `render_glass.py` for each state, then convert to
  JPEG into the matching imageset.

## What it is

You tell Kairos about one short walk you make often, such as eight minutes to the station. When you are
about to leave, Kairos looks at the rain minute by minute for the next hour and tells you, in words, how
wet that walk will be: "Soaked in 3 minutes", "A little damp", "Dry the whole walk". You can slide the walk
later to find the dry gap, and ask to be told when it arrives. The same thing sits on the lock screen and
in the Dynamic Island as a Live Activity, so you can read it without opening the app.

## Why it belongs in Kairos

Kairos means the opportune moment, and its line is "Not what time it is. What it's time for." This feature
answers exactly that: when is the moment to leave? It also speaks the way Kairos already does, with a felt
verdict in front and the number behind it.

## Where the idea came from

A concept video by Ben Louis, posted 2026-11-12: <https://x.com/BenLouisX/status/2120991777976926549>
("know how bad the rain is before you leave").

In our words, it shows a lock-screen card for "Your walk to the station · 8 min". Collapsed, it gives one
line about when the rain ends and a tiny rain chart. Opened, it gives a verdict for the walk, a scale from
Dry to Pouring, and an hour of minute bars with a window the length of the walk. Dragging that window later
changes the verdict from soaked, to a little damp, to dry, and then confirms a reminder for the dry time.

We take the idea and the flow. The layout, wording, colours and art below are our own. Do not copy the
original's screens.

## What you see

![Lock screen concept](images/001-lock-screen.png)

![In-app concept](images/001-in-app.png)

The pictures are sketches made by `images/make_001_concepts.py`. In the real thing the background is the
current Kairos painting, the type is the app's serif, and the cards use the same glass as the Why button.

### The five surfaces

1. **Lock screen, at a glance.** Two short serif lines about the rain itself in clock times ("Pouring until
   5:46." "Dry by 5:52."), a caption ("Station walk · you leave at 5:30"), and the mini chart with the walk
   marked.
2. **Lock screen, opened.** Walk name and length, the verdict, one italic line of reason, the Dry to
   Pouring scale, the hour of bars with the walk window and its times, and three buttons: **Earlier**,
   **Later** (each moves the walk 5 minutes), and **Wait for dry · 5:52**.
3. **Lock screen, after "Wait for dry".** The window jumps to the first dry gap, the verdict turns to "Dry
   the whole walk", the third button becomes **Leave now**, and a line confirms "I'll tell you at 5:52".
4. **In the app.** A walk card at the bottom of the main screen, above the attribution, shown only when a
   walk is set up and minute data exists. Here the window is dragged with a finger, with a light tick at
   each minute. The big number and headline stay as they are.
5. **Setting up a walk.** A sheet with: what it's called, how long it takes (2 to 30 minutes), when you
   usually leave (optional), an optional nudge before that time (off by default), and **Watch this walk**.
   Reached from the walk card's Edit, and from a new row in the place picker when no walk exists.

**Dynamic Island:** compact shows a rain glyph and the dry time ("5:52"); expanded shows surface 1.

### Words

Verdict (large) and reason (italic), chosen by the rules below.

| Verdict | Reason line examples |
|---|---|
| Dry the whole walk | "No umbrella." · "Leave at 5:52. No umbrella." |
| A few drops | "Barely there. Skip the umbrella." |
| A little damp | "Drizzle by then. Umbrella optional." |
| Properly wet | "Steady rain. Take the umbrella." |
| Soaked in N minutes | "Pouring now. It stops at 5:52." |
| Soaked before the corner | (when N is 1 or less) "Pouring. Wait if you can." |

For snow, sleet and hail use the existing precipitation words from `FeltPlainTalk.wet` for the reason line
and these verdicts: "Dry the whole walk", "A few flakes", "A dusting on your coat", "Snowed on", "Caked
in N minutes".

Other fixed strings:
- No rain in the hour: card collapses to one line, "Dry for the next hour." No Live Activity is offered.
- Rain never stops in the hour: third button reads **Lightest at 5:48** and moves the window to the
  lightest stretch; reason line ends "No dry gap this hour."
- Data older than its hour: "That was an hour ago. Open Kairos for a fresh look."
- Place without minute data: no card; the setup sheet says "Minute-by-minute rain isn't available here
  yet."
- Reminder notification: title "Dry now", body "Your walk to the station should stay dry until 6:10."

## Rules

**Data.** One hour of per-minute precipitation intensity (mm per hour) and chance, starting now.

**Scale position** (the worst minute inside the walk window):

| Label | mm per hour |
|---|---|
| Dry | under 0.05 |
| Mist | 0.05 to 0.5 |
| Drizzle | 0.5 to 2.5 |
| Rain | 2.5 to 7.6 |
| Pouring | 7.6 and over |

**Verdict** from the water that lands during the walk: add up `rate / 60` for each minute in the window
(millimetres). A minute counts as zero when its chance is under 30%.

| Water over the walk | Verdict |
|---|---|
| 0 | Dry the whole walk |
| under 0.05 mm | A few drops |
| 0.05 to 0.3 mm | A little damp |
| 0.3 to 1.0 mm | Properly wet |
| 1.0 mm and over | Soaked in N minutes, where N is the minute the running total passes 0.5 mm |

These thresholds are a starting point. Before shipping, run them through a year of real minutes the way
`tools/words` does for the hourly words, and adjust so "Soaked" stays rare and deserved.

**Dry gap.** The earliest start time, from now, where every minute of the walk is Dry. "Dry by" is the
first minute of the first run of Dry minutes at least as long as the walk.

**Window.** Starts at the usual leave time if that falls inside the hour, otherwise 5 minutes from now.
It cannot start in the past or run beyond the hour.

**Units.** The rate figure (shown small beside the scale, in the app only) follows the app's °F/°C
setting: inches per hour or millimetres per hour, through `FeltUnits.rain`.

## What iOS allows

- **No dragging on the lock screen.** Live Activities take taps on buttons and toggles only, so the drag
  lives in the app and the lock screen gets Earlier, Later and Wait for dry.
- **A Live Activity is a still picture until the app updates it.** Without a server, updates come only
  when you tap one of its buttons or open the app. So everything on it is written in clock times that stay
  true ("Dry by 5:52"), never "in 28 minutes". Countdown text that iOS animates by itself may be used for
  one "leave in 4 min" line.
- **The whole hour travels with the activity** (60 small numbers), so each button tap can recompute the
  verdict without the network.
- **It starts from the app.** The app must be open to start it; iOS ends it after a few hours. We end it
  ourselves when its hour is over or the walk window has passed.
- **Minute rain is regional.** Apple's weather service returns it for some countries only (the United
  States is covered; India is believed not to be, so Chennai would not show the card).
- **Reminders** are local notifications, and need permission. Ask only when "Wait for dry" is first tapped.

## Decisions already made

- Name on screen: no feature name; the card is titled with the walk's own name.
- One walk at first. The data model allows several.
- Uses the current location only, not the picked city (a walk in a city you aren't in makes no sense).
- No server and no push. Background refresh may be tried, but nothing depends on it.
- The nudge before the usual leave time is off by default and is an unconditional local notification
  ("Leaving at 5:30? See the rain on your walk."), because the app cannot check rain while closed.
- No new data leaves the device. The walk is stored in `UserDefaults`. Privacy label unchanged.
- Extension name `KairosLive`, bundle id `com.prabhuasokan.kairos.live`, same team.

## Still open (ask before building)

1. Lock-screen background: plain dark glass (default), or a small crop of the current painting.
2. Whether a second walk (the way home) is wanted in the first version.

## Build steps

**Step 1: minute data.**
- `Feel/Weather/Forecast.swift`: add `struct MinuteSample { date, mmPerHour, chance, kind }`.
- `Feel/Weather/Providers.swift`: add `minutes(at:)` to `WeatherKitProvider` using the service's minute
  forecast; return an empty list where it is nil. Add a staged set to `DemoForecast` behind
  `-demoMinutes pourThenDry` (the series drawn in the concept pictures: pouring, easing from minute 20,
  dry by minute 28), plus `drizzleAllHour` and `dryHour`.
- `AppModel`: hold `minutes`, loaded alongside the hours for the current location only.

**Step 2: the verdict.**
- New `Feel/Words/WalkVerdict.swift`: a pure function from (minutes, start, length, units) to
  `{ verdict, reason, scaleIndex, waterMM, dryStart?, lightestStart }`. No UI imports, so the extension
  and `tools/words` can compile it too.
- Add cases to the `tools/words` harness and review a year of real minutes for two cities.

**Step 3: the walk and the in-app card.** *Show me: simulator screenshots of surfaces 4 and 5.*
- New `Feel/Weather/Walk.swift`: `struct Walk: Codable { name, minutes, usualLeave? , nudge }` and its
  load/save.
- New `Feel/Views/WalkCard.swift` (card, bars, draggable window, haptic ticks) and
  `Feel/Views/WalkSetup.swift` (the sheet).
- `ContentView`: place the card between `FeltPanel` and the attribution; add the sheet. `PlacePicker`: add
  the "Set up a walk" row.

**Step 4: the Live Activity.** *Show me: lock screen and Dynamic Island in the simulator.*
- Add the `KairosLive` widget extension target to `Feel.xcodeproj` (the project uses synchronized folders,
  so a new `KairosLive/` folder is picked up once the target exists). Share `WalkVerdict.swift` and the
  bar view with it.
- Set "supports Live Activities" in the app's Info settings (`INFOPLIST_KEY_NSSupportsLiveActivities`).
- `WalkActivityAttributes`: fixed `name`, `minutes`; state `start`, `seriesStart`, the 60 rates as bytes,
  `reminderAt?`.
- Three intents for Earlier, Later, and Wait for dry / Leave now, each updating the state and, for the
  last, scheduling or cancelling the local notification.
- Start it from a **Show on lock screen** button on the walk card, offered only when rain falls inside the
  hour. Set its stale time to the end of the hour.

**Step 5: release.**
- New screenshot and a line in `marketing/appstore/listing.md`; a sentence in the review notes on how to
  see it without rain (the `-demoMinutes` flag is debug only, so describe the dry-hour state instead).
- Bump the version; follow the existing archive and upload steps.

## Done means

- [ ] With `-demoMinutes pourThenDry`, the walk at 5:30 reads "Soaked in 3 minutes"; dragged to 5:44 it
      reads "A little damp"; at 5:52 or later, "Dry the whole walk".
- [ ] "Wait for dry" moves the window to the first dry gap and a notification arrives at that minute.
- [ ] The Live Activity shows surfaces 1 to 3, its buttons work with the phone locked, and it ends by
      itself after its hour.
- [ ] Nothing on the Live Activity is wrong ten minutes later with no update (no relative times).
- [ ] In a place with no minute data, and in a dry hour, no broken or empty card appears.
- [ ] VoiceOver reads the verdict, the reason and the window times; the bars are one summarised element.
- [ ] The existing screen is unchanged when no walk is set up.
- [ ] Tested on the iPhone 15 Pro, not only the simulator.

## Check before starting

- Whether the current iOS lets Live Activities do more than buttons and toggles (if dragging is now
  allowed, move the drag to the lock screen).
- Which countries the minute forecast covers today, and its exact field names.
- The size limit for a Live Activity's state (the 60 bytes plan assumes about 4 KB).
- Whether the post is still up, and whether its author has shipped it as a product; keep ours distinct.
