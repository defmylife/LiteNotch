---
name: live-capture
version: 2
description: Capture the open panel from the real running app (real Liquid Glass, active look, glass z-order) in every look (Attached/Island × Glass/Solid × Dark/Light) and any tab, as labelled contact sheets. Use for any visual change to the open panel or toast, when asked for previews, "render every variant", before/after of glass or palette, or to check a fix in the real app. Snapshots cannot show glass; this can.
---

# Live capture

Run `scripts/live-capture.py`; do not write a new capture loop. It launches
`dist/LiteNotch-bench.app` once per look with an empty temp data dir, opens
the panel on a tab by code (`LITENOTCH_BENCH_OPEN`, `LITENOTCH_BENCH_TAB`,
never a click), captures the top of the screen with `screencapture`, and
writes one PNG per look plus `sheet-<label>-<tab>.png` per tab.

Use it instead of `sample-sheet` / `LiteNotchSnapshot` whenever glass,
the key/active look, the window appearance or what is drawn over what
matters: `ImageRenderer` draws none of those.

## The user's screen is in use

The script handles it; keep it that way when changing it:
- a dialog says what will happen first (Cancel, or it starts after 10 s);
  `--no-warn` only when the user asked not to be asked;
- before each shot it waits until keyboard and mouse have been still 2 s,
  and retakes a shot if they were touched while it was taken (3 tries;
  names still touched are listed at the end: look at them before trusting);
- it quits a running LiteNotch and reopens that same copy afterwards,
  then posts a "Done" notification.
Tell the user in one line before running that it will take over the top of
the screen for about 6 s a shot. Never click or type into the app while it
runs (a past click sweep opened a menu that took over the Mac).

## Pick the options from the request

| User wants | Flags |
|---|---|
| every look, Home (default) | `--out DIR` |
| other tabs | `--tabs home clipboard agents settings ...` |
| a sub-page | `--tabs agents.usage timer.meeting` |
| the toast (a banner, panel closed) | `--tabs toast` (sent with the bundled `litenotch notify`) |
| fewer looks | `--styles island`, `--materials glass`, `--themes dark` |
| before / after | run on each build with `--label before` / `--label after`, same `--out` |
| the code has changed since the last bench build | `--build` |
| slow machine, half-drawn shots | `--settle 6` |

Put `--out` in the scratchpad; send the sheets with SendUserFile.

## Limits

- The backdrop is whatever is behind the panel (desktop, windows): glass
  takes its colour from it, so compare looks from one run, not across days.
- Only the top centre, 660 x 340 pt (the open panel, or the toast); the closed notch
  is `sample-sheet`'s job.
- State is set through the saved settings and `LITENOTCH_BENCH_COMMANDS`
  (a drink, so the gauges have levels); a look that needs other state needs
  another command there.
- Needs Screen Recording for the terminal running it (macOS asks once) and
  Pillow.
