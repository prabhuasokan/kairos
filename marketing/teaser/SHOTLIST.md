# Kairos teaser — shot list (≈28 s, no score yet)

Two kinds of footage, cut together:
- **AI** — Seedance 2.0 image-to-video on fal (`bytedance/seedance-2.0/image-to-video`),
  always seeded from our own art (icon, scene paintings) so it looks like the app.
  Start + end frames let a painting transform into its sibling (rain → clear, NYC → La Jolla).
- **UI** — real simulator screen recordings (crisp text), floated as a phone in the painting.

| # | Time | Shot | Source |
|---|------|------|--------|
| 1 | 0–3 s | Black. The crescent from the icon ignites; sun flares on its rim; clouds drift. Slow push in. | AI · start frame = icon art |
| 2 | 3–5 s | Push through the crescent into rain on glass; a fingertip taps the Kairos icon; app zooms open. | AI bridge → UI `01_open` |
| 3 | 5–8 s | Macro on the UI: "72° feels" counts up from °C, "Sticky and rainy" settles. Drops slide over the glass. | UI `02_units_flip` |
| 4 | 8–10 s | The card flips: plain words → the numbers → back. | UI `02_units_flip` |
| 5 | 10–15 s | Finger sweeps the sun dial; day → golden hour → night → morning; paintings cross-dissolve. | UI `03_dial_scrub` |
| 6 | 15–18 s | "Eyeball" shot: Washington Square in drizzle; rain thins, clouds part, wet stone catches light. | AI · start `manhattan_autumn_day_rain`, end `manhattan_autumn_day_clear` |
| 7 | 18–22 s | Fast pivot west: NYC painting whips into La Jolla cliffs at golden hour, then SF fog, then the Bay. Fleeting. | AI · start NYC, end `lajolla_autumn_dusk_clear`, + quick cuts |
| 8 | 22–27 s | Tap **Why**. "In everyday words" writes itself; the forecasters' raw text scrolls below. | UI `05_why` (to record) |
| 9 | 27–28 s | Hold / fade — ending handled separately. | — |

Footage status: `01_open`, `02_units_flip`, `03_dial_scrub` recorded. To record: `04_place_switch` (La Jolla), `05_why`.

Budget: drafts at 720p ≈ $0.30/s → ~25 s of AI ≈ $8 per pass; finals at 1080p ≈ $0.68/s → ~$17.
Plan for 2–3 drafts per AI shot: **~$35–50 total**.
