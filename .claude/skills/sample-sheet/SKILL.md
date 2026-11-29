---
name: sample-sheet
description: Render before/after PNG sample sheets of the closed notch (peeks, pairs, music, any fixture) in the four layouts (Attached/Island × notch/no notch), with and without the waiting dot, drawn by the app's own views. Use when asked for a sample sheet, before/after images, or to show how a notch or layout change looks.
---

# Sample sheets

Run `scripts/sample-sheet.py`; do not write a new renderer. The drawing is
`SampleRenderer.swift` (`LiteNotchSnapshot --samples <pattern,...>`, tested in
`SampleRendererTests`), like `--previews` for `scripts/previews.sh`. The script
checks each git ref out into a temporary worktree, runs that, and composes one
PNG per layout with one column per ref (refs older than SampleRenderer get the
same drawing pasted in, `LEGACY_*`). The repository is never changed. About 40 s for two refs.

## Pick the options from the request

| User wants | Flags |
|---|---|
| this branch vs main (default) | none (`--refs origin/main WORKTREE`) |
| only one version, no comparison | `--refs WORKTREE` (or `--refs main`) |
| compare releases / three columns | `--refs v0.2.7-beta origin/main WORKTREE` |
| which items | `--only peek-*` (default), `--only pair media pomodoro`, any name or glob in `macos/Fixtures` |
| which layouts | `--layouts attached-notch island-notch notchless island-notchless` (default all) |
| with / without the dot | `--dot both` (default), `--dot on`, `--dot off` |
| more of the image (open panel, banner below) | `--crop 220` (pixel height, 2x; default 120 = closed notch) |
| where | `--out <dir>`; put it in the scratchpad |

`WORKTREE` includes uncommitted changes to tracked files (not new untracked
files: commit or `git add` them first). Needs Pillow (`python3 -m pip install
--user pillow`).

```sh
scripts/sample-sheet.py --out <scratchpad>/sheets
scripts/sample-sheet.py --only pair body day --dot off --layouts attached-notch notchless --out <scratchpad>/pairs
```

The script prints the PNG paths (`sheet-<layout>.png`). Open at least the
sheet for the layout the change targets with Read and check it before
reporting; give the user the full absolute paths.

## Something it cannot do yet

- A case with no fixture: add it to the core's fixtures example
  (`cargo run -p litenotch-core --example fixtures -- macos/Fixtures`).
- A new variant (theme, shrink…): add it in `SampleRenderer.layouts` /
  `renderAll` and its test, then a `--` flag in the script if it should be
  optional.
- Legacy anchor not found (only for old refs): update `LEGACY_ANCHOR`.
- The red dashed camera outline assumes the snapshots' 185 × 32 pt notch
  (`NOTCH_PX`).

Improve the script rather than working around it, so the next run reuses it.
