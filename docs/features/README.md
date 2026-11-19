# Kairos feature requests

Ideas we may build later, each written so it can be built straight from its page.

| # | Feature | Status | Added | In one line |
|---|---------|--------|-------|-------------|
| 001 | [Rain, minute by minute](001-rain-on-your-walk.md) | Shipping in 1.2.1 (submitted 2026-11-18; replaced 1.2 in review) | 2026-11-17 | What the rain is doing in the next hour and when it stops, in the app and on the lock screen. |

Status is one of: **Idea** (written up, not started), **Building**, **Shipped** (with the version), **Dropped** (with the reason).

## To build one

Say "Let's execute feature 001" (or name it). The page is the brief:

1. Read the whole page, then check the "Check before starting" list, because iOS and the code move on.
2. Use the defaults under "Decisions already made". Ask only about anything listed under "Still open".
3. Build in the order given under "Build steps", and stop at each "Show me" point with a preview.
4. Finish against "Done means". Then set the status here and on the page.

## To add one

Copy the headings from 001 into `NNN-short-name.md`, add a row above, and put pictures in `images/` as
`NNN-what-it-shows.png`. Every page has, in this order:

- **What it is** and **Why it belongs in Kairos**: two short paragraphs.
- **Where the idea came from**: link and a description in our own words. We draw our own pictures and do
  not copy other people's designs or screenshots into this repo.
- **What you see**: concept pictures and the exact words on screen.
- **Rules**: the logic, with real numbers.
- **What iOS allows**: limits that shape the design.
- **Decisions already made** and **Still open**.
- **Build steps**: ordered, with file names.
- **Done means**: a checklist that can be tested.
- **Check before starting**: facts that may have gone stale.
