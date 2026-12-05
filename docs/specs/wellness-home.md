# Wellness Home — spec (PoC, fork-only)

Status: draft, 2026-12-05. Owner: Sea. Mockups: https://claude.ai/artifact/Erf6Fb6p6BXngeBFoNNTHy (top row "v2").
Repo: Sea's fork of LiteNotch. Read CLAUDE.md first: it wins over this file on rules, invariants and budgets.

## 1. Goal

Make Home help Sea look after himself through the workday without judging his time:

1. **Day Bookends**: a morning check-in (mood 1–5 + stoic prompt + one-line intention) and an evening review (mood + one of three review questions + "Today, plainly" facts).
2. **Garden**: today's plant grows with each "watering" (a completed break, a water or stretch refill, a saved reflection). It never withers, no streaks.
3. **Weekly Mirror**: a Home card page with 7 days of plant, mood, decisions and screen time, one "noticed" line and one "try this week" suggestion.
4. **Decision load**: count the decisions Sea makes in the notch, plus app switches.
5. **Wellness analytics**: a panel view with 14-day series per metric, own-average line, and rule-based suggestions that show their reason and source.

Non-goals (PoC): Notion diary write (phase 2, needs the diary link and schema), polling of any kind, uploading anything, LLM-generated advice, a sixth tab icon.

## 2. Decisions (defaults used by the build; Sea can overturn)

| # | Question | Default | Why |
|---|---|---|---|
| D1 | What day does wellness data belong to? | The Day progress day: turns over at 03:00 local (`day::ROLLOVER_MS`) | A late night counts as the day it started, same as the day card. |
| D2 | Where is wellness history stored? | Its own section `wellness` in `Persisted`, own module, never part of `analytics` or its export | Analytics is built to be uploadable one day and can be switched off and cleared; personal wellness data must never be uploadable and must not vanish when analytics is turned off. |
| D3 | What counts as a decision? | Explicit user actions in the notch only: Allow, Deny, Pass pressed by the user, an AskUserQuestion answered, a plan (ExitPlanMode) decided. An automatic Pass (expiry/timeout, `state.rs` ~1711) does not count | "Decision" means Sea chose. Decisions made in a terminal or chat are invisible to the app; the UI says "in the notch". |
| D4 | App switches | Count `front_app` changes per day (already reported on `didActivateApplicationNotification`); store the count only, never bundle ids | No polling, no app names on disk. |
| D5 | Diary in the PoC | Local only: the morning/evening entries are saved in `wellness` (text capped at 500 chars, sanitized like other captured text). A "Copy for Notion" button copies a Markdown block | Diary DB link/schema unknown; keeps the PoC offline. Notion write = phase 2 via the Swift ClaudeWeb pattern with a per-action Save. |
| D6 | Judgement | No red, no "too much", no score. Facts plus "your average". Suggestions are phrased as invitations | Tang's principle: "nothing here limits or judges their time". |
| D7 | Defaults | Every wellness feature is off by default (`settings.wellness.enabled = false`) | Matches every other wellbeing feature; keeps upstreaming possible. |
| D8 | History length | 90 days, like analytics `RETAIN_DAYS` | Enough for 14-day charts and averages. |
| D9 | Export (added 2026-12-05, Sea) | Settings › Day › Wellness and Settings › Privacy each get **Export…**: the system save panel, then a CSV. Wellness: one row per day with anything recorded (all counts and both moods); intention and review only with "Export what I wrote" ticked. Usage statistics: one `date,feature,count` row per stored count. The CSV is built in the core (`csv.rs`, `wellness/export.rs`, `Analytics::csv`); the shell sends `export_csv {kind, path, include_text}` with the path the user picked, the core checks it (absolute, `.csv`, no `..`) and the runtime writes it owner-only (0600) | Sea wants the data out. A local file the user chooses is not an upload, so D2 still holds; nothing is sent anywhere. Fields that start like a formula get a leading `'`. The user's own export does not move analytics' `exported_through`, which belongs to the (unbuilt) upload. |
| D10 | Confirm before any delete (added 2026-12-05, Sea) | Every user action that deletes stored data first shows a question over the panel (`DeleteConfirm`): what will go, "This cannot be undone.", Cancel and the destructive button. Covered: Clear counts and turning Usage statistics off (which clears it), Delete wellness history, Clear clipboard history, turning Keep after restart off (history deleted at quit), lowering History size below what is kept, Clear inbox, deleting a calendar event. Turning wellness off never deletes; deleting is its own button | Sea: "warn before deleting anything". The old two-click `ConfirmPill` did not say what goes or that it cannot be undone. Not asked: removing one clipboard item with its own ×, and dismissing a notification: one visible thing, removed by a control on that very thing. |

## 3. Architecture: BE (Rust core) vs FE (Swift shell)

Rule: everything Tang could take lives in the core and in plain SwiftUI views; anything Sea-specific (Notion, advice copy) sits behind its own file/flag so it can be left out of a PR.

### BE — `crates/core/src/wellness/` (new module, pure, no I/O)

| File | Contents | Upstreamable? |
|---|---|---|
| `mod.rs` | `WellnessConfig`, `Wellness` struct, `apply`-style methods taking `now_ms`, `to_persisted` / `from_persisted` | yes |
| `ledger.rs` | `WellnessDay { screen_ms, longest_stretch_ms, breaks, water_refills, stretch_refills, decisions: Decisions { allow, deny, pass, answers, plans }, app_switches, mood_am: Option<u8>, mood_pm: Option<u8>, intention, review }`, keyed by D1 day; retention 90 days | yes |
| `prompts.rs` | Stoic prompt bank (themes: control, premeditatio, evening review, memento mori, amor fati, view from above, gratitude, people), shuffle-bag picker seeded by day: no repeat until the bag is empty, never the same theme two days running; gentler theme after low mood; rest-leaning prompt after a decision-heavy day (> 1.3 × own average) | yes |
| `garden.rs` | `stage(waterings) -> 0..=4` (0, 1, 2–3, 4–5, 6+) | yes |
| `insights.rs` | Rule list → `Insight { id, kind, text, why, source }`. Rules need ≥ 5 days of data. PoC rules: long sitting (longest stretch > 90 min on ≥ 3 of last 7 days → stand every 30–60 min, source Dunstan et al., Diabetes Care 2012); decision-heavy day (> 1.3 × avg → batch approvals during focus, source "your own data"); best-mood days vs screen time (noticed line only, no advice) | fork-first (copy is opinionated) |

Screen time and stretches come from the existing presence signal (`Core::is_away`): the core already knows when the screen goes away and comes back, so it accumulates `screen_ms` and the current stretch on those transitions only. Bookend wakes join `next_deadline` (day start for morning, day end for evening). Nothing new wakes per second; the view model carries times, the shell draws.

**Core wiring (`state.rs`)**: call into `Wellness` where events already happen: the decision branch (~1503–1517, user decisions only), the AskUserQuestion/plan answer path, completed breaks (pomodoro complete, not skip), body refills (Drink/Stretch taps), `front_app` input, presence changes. Keep `state.rs` changes to one-line calls.

**Commands** (`state::Command`): `wellness_mood {slot: "am"|"pm", value: 1..=5}`, `wellness_intention {text}`, `wellness_review {question: 0..=2, text}`, `wellness_prompt_next`. **View model** (`ViewModel.wellness`, absent when disabled): `{ today: {…counts…, plant_stage, bookend: "morning"|"day"|"evening", prompt: {theme, text}, intention, mood_am, mood_pm}, week: [7 × {day, plant_stage, mood, decisions, screen_ms}], series: {metric: [14 numbers]}, averages, insights: [...] }`. Update `schema.rs` and regenerate `macos/Fixtures`.

### FE — Swift shell (`macos/Sources/LiteNotchUI/`)

| File | Contents |
|---|---|
| `Wellness/CheckInCard.swift` | Morning card: 5 faces (round outlined buttons, arc mouths, as the reference image), prompt, one-line field, Save, Another prompt |
| `Wellness/EveningReviewCard.swift` | Faces, 3 question chips, two-line field, Save / Skip tonight, "Today, plainly" facts |
| `Wellness/WeekCard.swift` | 7-day garden row + mood + decisions + screen hours; Noticed; Try this week; link to analytics |
| `Wellness/WellnessAnalyticsView.swift` | Metric list (selectable), 14-bar chart with dashed own-average line, 2 suggestion cards with "Why: … (source)" |
| `Wellness/PlantIcon.swift` | Stroke plant drawn per stage (reuse `GrowthIcon` style) |
| `Models.swift` | `HomeCardPick` gains pages `reflect` and `week`; Auto shows `reflect` while a bookend is due |
| `SettingsTab.swift` | Settings › Day › Wellness: on/off, morning on/off, evening on/off, analytics on/off |
| `Wellness/DiaryExport.swift` | "Copy for Notion" Markdown (fork-only; Notion client is phase 2) |

Views hold no logic: everything they show comes from the view model. Analytics view is opened from Home (Week card link), not a new tab (CLAUDE.md: no room for a sixth left icon). Dots/swipe follow existing `CardPageDots` rules.

## 4. Done when

- `cargo test` passes with new unit tests for ledger (03:00 rollover, retention, auto-Pass not counted), prompts (no repeat within bag, theme rule), garden stages, insights (thresholds, < 5 days → none).
- Swift tests pass (`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path macos`), snapshots for the four new views, Swift coverage gate still met.
- `scripts/bench.sh --check` within budget, plus a new `wellness` scenario (panel open on the Week card).
- With wellness off, the view model and disk file are byte-identical to today's (no `wellness` key written).
- CLAUDE.md gains a "Wellness" section (what is counted, D1–D8 with reasons, no polling). The polling opt-in rule is NOT added (Sea has not confirmed it).
- D9: Export… for wellness and usage statistics writes a CSV only to the file chosen in the save panel; core tests for the CSV (quoting, formula guard, text only when asked) and the path check, a runtime test that writes the file 0600.
- D10: every delete path in D10 asks first; turning wellness off keeps the history (core test); Swift tests for the questions' text and that nothing is sent before Delete.
- Commits on branch `wellness-home` off fresh `main`, as `defmylife` noreply. Not pushed.

## 4b. v2 layout (2026-12-05)

Home's wellness pages follow the v2 mockups (Day garden + decisions, B1 Morning check-in, Evening review, Week, Wellness analytics): wide big card plus two right-hand cards; the timer/agents/inbox list stays on the non-wellness pages. Details and the wording choices are in CLAUDE.md › Wellness. The diary database link lives only in Sea's local notes, never in this repo.

## 5. Phase 2 (not in this build)

Notion diary write (Swift, ClaudeWeb pattern, Keychain token, Insert-content integration shared to the diary DB only, per-action Save, offline queue retried on panel open); prompts from a Notion DB (reuse the quotes-sync design); more insight rules.

## Appendix A — current analytics: is it tidy?

Read `crates/core/src/analytics.rs` (509 lines) and its call sites, 2026-12-05.

Good, keep as is:
- Typed enum `Feature` is the only way to count something; no free-form strings, day granularity only, 90-day retention, export returns nothing unless `share` is on. This is a sound privacy design.
- Small, pure, well tested (`analytics survive a restart`, clear/disable tests).

Weak spots (none urgent):
1. **Day boundary is local midnight** (`day_index(now, offset)`), while Day progress turns over at 03:00. Fine for feature counts; wrong for wellness, hence D1 and a separate module.
2. **Keys are strings on disk** (`BTreeMap<String, u32>` via `Feature::name()`), duplicating the serde names. It does let old files with retired features load (e.g. `TabNow`), so keep it; a test that `name()` matches serde would stop drift.
3. **`AgentPass` mixes user Pass and automatic Pass** (`state.rs` ~1711). Matters only if analytics is used for decisions; wellness counts its own (D3). Optional: add `AgentPassAuto`.
4. **UTC offset lives in `settings.pomodoro.utc_offset_secs`** but analytics and day progress also use it. A naming smell, not a bug; moving it would need a settings migration, so leave it.
5. Retention prune runs on every `record` (90 entries): negligible.

Verdict: no refactor needed. Do not bend analytics into wellness storage (D2).
