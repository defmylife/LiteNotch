//! Wellness: a morning check-in and an evening review (the day's
//! bookends), today's plant, a week at a glance and the user's own numbers
//! over two weeks. Off by default (D7); while off nothing is counted, the
//! view model has no `wellness` and nothing is written.
//!
//! What is counted, per Day progress day (03:00 to 03:00, D1): screen time
//! and the longest stretch at the screen (from the presence the shell
//! already reports, on its changes only), completed breaks, water and
//! stretch refills, decisions made in the notch (D3: the user's own Allow,
//! Deny, Pass, answers and plans; an approval that expired is not one) and
//! how often the front app changed (D4: a count, never which app). History
//! is its own section of the saved file, never part of analytics or its
//! export (D2), kept 90 days (D8). The text the user writes stays on this
//! Mac (D5); "Copy for Notion" only puts it on the pasteboard at a click.
//!
//! Nothing here wakes by the second: the view model carries times (when
//! screen time started counting) and changes only on events, at the
//! bookends' edges and at 03:00 (`next_deadline`).

pub mod diary;
pub mod export;
pub mod garden;
pub mod insights;
pub mod ledger;
pub mod prompts;

use serde::{Deserialize, Serialize};

use crate::agent::hooks::truncate_chars;
use crate::agent::sanitize;
use crate::day::{self, DayConfig};
pub use insights::{Insight, InsightKind};
pub use ledger::{DecisionKind, Decisions, Ledger, Review, WellnessDay};
use prompts::{Lean, Theme, PROMPTS};

/// Longest intention or review kept, in characters.
pub const TEXT_CHARS: usize = 500;
/// Lines kept of a review (the field has two).
pub const REVIEW_LINES: usize = 2;
/// Days in the analytics series.
pub const SERIES_DAYS: u32 = 14;
/// Days in the week card.
pub const WEEK_DAYS: u32 = 7;

/// The evening's three questions; the review says which one it answers.
pub const REVIEW_QUESTIONS: [&str; 3] = [
    "What did I do well today?",
    "Where did I fall short, and what was in my control?",
    "What will I do differently tomorrow?",
];

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct WellnessConfig {
    pub enabled: bool,
    /// The morning check-in is offered.
    pub morning: bool,
    /// The evening review is offered.
    pub evening: bool,
    /// Two-week series and suggestions.
    pub analytics: bool,
}

impl Default for WellnessConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            morning: true,
            evening: true,
            analytics: true,
        }
    }
}

impl WellnessConfig {
    /// Settings files and view models leave the section out while it is
    /// untouched, so they stay as they were before wellness existed.
    pub fn is_default(&self) -> bool {
        *self == Self::default()
    }
}

/// What is saved.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersistedWellness {
    pub days: Ledger,
    /// Prompts not yet shown in this round.
    pub bag: Vec<u16>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Slot {
    Am,
    Pm,
}

/// Which part of the day it is for Home.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Bookend {
    /// The check-in is due: from 03:00 to the middle of office hours, until
    /// given or skipped.
    Morning,
    Day,
    /// The review is due: from the end of office hours to 03:00.
    Evening,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PromptView {
    pub theme: Theme,
    pub label: String,
    pub text: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TodayView {
    /// When today began (03:00 local).
    pub day_ms: u64,
    pub bookend: Bookend,
    pub prompt: Option<PromptView>,
    pub intention: Option<String>,
    pub mood_am: Option<u8>,
    pub mood_pm: Option<u8>,
    pub review: Option<Review>,
    pub questions: Vec<String>,
    /// Screen time counted up to `screen_since_ms`; while that is set the
    /// shell adds the time since.
    pub screen_ms: u64,
    pub screen_since_ms: Option<u64>,
    pub longest_stretch_ms: u64,
    pub breaks: u32,
    pub water_refills: u32,
    pub stretch_refills: u32,
    pub decisions: Decisions,
    pub decisions_total: u32,
    pub app_switches: u32,
    pub waterings: u32,
    pub plant_stage: u8,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WeekDay {
    pub day_ms: u64,
    pub plant_stage: u8,
    pub mood: Option<u8>,
    pub decisions: u32,
    pub screen_ms: u64,
}

/// One metric over `SERIES_DAYS`, oldest first, with the user's own
/// average over the days that have data.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Series {
    pub metric: String,
    pub label: String,
    pub unit: String,
    pub values: Vec<u32>,
    pub average: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct WellnessView {
    pub today: TodayView,
    pub week: Vec<WeekDay>,
    /// Empty while analytics is off.
    pub series: Vec<Series>,
    /// Empty while analytics is off or before five days of data.
    pub insights: Vec<Insight>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Wellness {
    cfg: WellnessConfig,
    ledger: Ledger,
    bag: Vec<u16>,
    /// Screen time counted since then; `None` while away or off.
    screen_since: Option<u64>,
    /// The current stretch at the screen began then.
    stretch_since: Option<u64>,
    /// The day being counted, to notice 03:00.
    day: Option<u32>,
    wake: Option<u64>,
}

/// One line of the user's own text, cleaned and capped, or `None` if empty.
fn clean(text: &str, lines: usize) -> Option<String> {
    let kept: Vec<&str> = text
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty())
        .collect();
    let joined = if lines <= 1 {
        kept.join(" ")
    } else {
        let mut head: Vec<String> = kept.iter().take(lines - 1).map(|l| l.to_string()).collect();
        let rest = kept
            .iter()
            .skip(lines - 1)
            .copied()
            .collect::<Vec<_>>()
            .join(" ");
        if !rest.is_empty() {
            head.push(rest);
        }
        head.join("\n")
    };
    let joined = sanitize(&joined.replace('\t', " "));
    let out = truncate_chars(joined.trim(), TEXT_CHARS);
    (!out.is_empty()).then_some(out)
}

impl Wellness {
    pub fn from_persisted(cfg: WellnessConfig, saved: Option<PersistedWellness>) -> Self {
        let saved = saved.unwrap_or_default();
        Self {
            cfg,
            ledger: saved.days,
            bag: saved.bag,
            ..Self::default()
        }
    }

    /// Written while on, or while history is kept from when it was on; a
    /// user who never turned it on gets no `wellness` in the file.
    pub fn to_persisted(&self) -> Option<PersistedWellness> {
        (self.cfg.enabled || !self.ledger.is_empty()).then(|| PersistedWellness {
            days: self.ledger.clone(),
            bag: self.bag.clone(),
        })
    }

    /// The history as CSV (D9), what the user wrote only if asked.
    pub fn csv(&self, include_text: bool) -> String {
        export::csv(&self.ledger, include_text)
    }

    /// Days with anything recorded, for the delete confirmation.
    pub fn days_kept(&self) -> u32 {
        self.ledger.days().filter(|(_, d)| d.has_data()).count() as u32
    }

    /// "Delete wellness history" (D10, after the shell's confirmation): every
    /// day goes, today's counting starts again from now. Turning wellness off
    /// never calls this.
    pub fn clear(&mut self, now: u64) -> bool {
        let had = !self.ledger.is_empty();
        self.ledger.clear();
        if self.screen_since.is_some() {
            self.screen_since = Some(now);
            self.stretch_since = Some(now);
        }
        had
    }

    pub fn enabled(&self) -> bool {
        self.cfg.enabled
    }

    pub fn set_config(&mut self, cfg: WellnessConfig, now: u64, offset: i32) -> bool {
        let mut changed = false;
        if self.cfg.enabled && !cfg.enabled {
            // The screen time so far is today's; then counting stops.
            changed = self.flush(now, offset);
            self.screen_since = None;
            self.stretch_since = None;
            self.wake = None;
        }
        self.cfg = cfg;
        changed
    }

    pub fn next_deadline(&self) -> Option<u64> {
        self.wake
    }

    /// Adds the screen time since the last count to today (and the stretch
    /// so far to today's longest), and counts on from `now`.
    fn flush(&mut self, now: u64, offset: i32) -> bool {
        let Some(since) = self.screen_since else {
            return false;
        };
        let day = day::day_of(now, offset);
        self.add_screen(day, since, now);
        self.screen_since = Some(now.max(since));
        true
    }

    fn add_screen(&mut self, day: u32, since: u64, until: u64) {
        let stretch = self.stretch_since.map(|s| until.saturating_sub(s));
        let d = self.ledger.day_mut(day);
        d.screen_ms = d.screen_ms.saturating_add(until.saturating_sub(since));
        if let Some(len) = stretch {
            d.longest_stretch_ms = d.longest_stretch_ms.max(len);
        }
    }

    /// Brings counting to `now`: the day turning over, the user going away
    /// or coming back, today's prompt. Returns whether anything to save
    /// changed.
    pub fn settle(&mut self, now: u64, offset: i32, counting: bool, office: &DayConfig) -> bool {
        if !self.cfg.enabled {
            return false;
        }
        let today = day::day_of(now, offset);
        let mut changed = false;
        if let Some(prev) = self.day.filter(|&d| d < today) {
            // Up to 03:00 belongs to the day before.
            let edge = day::day_start_ms(prev + 1, offset);
            if let Some(since) = self.screen_since.filter(|&s| s < edge) {
                self.add_screen(prev, since, edge);
                self.screen_since = Some(edge);
                self.stretch_since = self.stretch_since.map(|s| s.max(edge));
                changed = true;
            }
        }
        self.day = Some(today);
        match (counting, self.screen_since) {
            (true, None) => {
                self.screen_since = Some(now);
                self.stretch_since = Some(now);
            }
            (false, Some(_)) => {
                changed |= self.flush(now, offset);
                self.screen_since = None;
                self.stretch_since = None;
            }
            _ => {}
        }
        if self.cfg.morning && self.ledger.get(today).and_then(|d| d.prompt).is_none() {
            self.next_prompt(today);
            changed = true;
        }
        self.ledger.prune(today);
        self.wake = self
            .edges(today, offset, office)
            .into_iter()
            .find(|&t| t > now);
        changed
    }

    /// The middle and the end of today's office hours: the morning check-in
    /// is offered until the first, the evening review from the second.
    fn marks(today: u32, offset: i32, office: &DayConfig) -> (u64, u64) {
        let midnight = day::local_midnight_ms(today, offset);
        let (start, end) = (u64::from(office.start_min), u64::from(office.end_min));
        let mid = start + end.saturating_sub(start) / 2;
        (midnight + mid * 60_000, midnight + end * 60_000)
    }

    /// Midday, the end of office hours and the next 03:00, in order.
    fn edges(&self, today: u32, offset: i32, office: &DayConfig) -> [u64; 3] {
        let (mid, end) = Self::marks(today, offset, office);
        let mut out = [mid, end, day::day_start_ms(today + 1, offset)];
        out.sort_unstable();
        out
    }

    fn bookend(&self, now: u64, offset: i32, office: &DayConfig) -> Bookend {
        let today = day::day_of(now, offset);
        // A day off asks nothing (Sea, 2026-12-05).
        if !day::is_office_day(office, today) {
            return Bookend::Day;
        }
        let (mid, end) = Self::marks(today, offset, office);
        let d = self.ledger.get(today).cloned().unwrap_or_default();
        let checked_in = d.mood_am.is_some() || d.intention.is_some() || d.skipped_am;
        let reviewed = d.mood_pm.is_some() || d.review.is_some() || d.skipped_pm;
        if self.cfg.morning && now < mid && !checked_in {
            Bookend::Morning
        } else if self.cfg.evening && now >= end && !reviewed {
            Bookend::Evening
        } else {
            Bookend::Day
        }
    }

    /// How to lean today's prompt, from yesterday (and this morning's mood).
    fn lean(&self, today: u32) -> Lean {
        let yesterday = today.checked_sub(1).and_then(|d| self.ledger.get(d));
        let mood = self
            .ledger
            .get(today)
            .and_then(|d| d.mood_am)
            .or_else(|| yesterday.and_then(WellnessDay::mood));
        if mood.is_some_and(|m| m <= 2) {
            return Lean::Gentle;
        }
        let before: Vec<u32> = self
            .ledger
            .range(today.saturating_sub(2), SERIES_DAYS)
            .into_iter()
            .filter(|(d, day)| *d + 1 < today && day.has_data())
            .map(|(_, day)| day.decisions.total())
            .collect();
        if let (Some(y), false) = (yesterday, before.is_empty()) {
            let avg = f64::from(before.iter().sum::<u32>()) / before.len() as f64;
            if avg > 0.0 && f64::from(y.decisions.total()) > insights::HEAVY_FACTOR * avg {
                return Lean::Rest;
            }
        }
        Lean::Any
    }

    fn next_prompt(&mut self, today: u32) {
        let avoid = today
            .checked_sub(1)
            .and_then(|d| self.ledger.get(d))
            .and_then(|d| d.prompt)
            .and_then(|i| PROMPTS.get(usize::from(i)))
            .map(|p| p.theme);
        let lean = self.lean(today);
        let seed = today.wrapping_mul(31).wrapping_add(self.bag.len() as u32);
        let i = prompts::pick(&mut self.bag, seed, avoid, lean);
        self.ledger.day_mut(today).prompt = Some(i);
    }

    /// "Another prompt".
    pub fn prompt_next(&mut self, now: u64, offset: i32) -> bool {
        if !self.cfg.enabled {
            return false;
        }
        self.next_prompt(day::day_of(now, offset));
        true
    }

    /// Runs `f` on today's entry while on; returns whether it ran.
    fn today(&mut self, now: u64, offset: i32, f: impl FnOnce(&mut WellnessDay)) -> bool {
        if !self.cfg.enabled {
            return false;
        }
        f(self.ledger.day_mut(day::day_of(now, offset)));
        true
    }

    pub fn mood(&mut self, slot: Slot, value: u8, now: u64, offset: i32) -> bool {
        if !(1..=5).contains(&value) {
            return false;
        }
        self.today(now, offset, |d| match slot {
            Slot::Am => d.mood_am = Some(value),
            Slot::Pm => d.mood_pm = Some(value),
        })
    }

    pub fn intention(&mut self, text: &str, now: u64, offset: i32) -> bool {
        let text = clean(text, 1);
        self.today(now, offset, |d| d.intention = text)
    }

    pub fn review(&mut self, question: u8, text: &str, now: u64, offset: i32) -> bool {
        if usize::from(question) >= REVIEW_QUESTIONS.len() {
            return false;
        }
        let text = clean(text, REVIEW_LINES);
        self.today(now, offset, |d| {
            d.review = text.map(|text| Review { question, text })
        })
    }

    pub fn skip(&mut self, slot: Slot, now: u64, offset: i32) -> bool {
        self.today(now, offset, |d| match slot {
            Slot::Am => d.skipped_am = true,
            Slot::Pm => d.skipped_pm = true,
        })
    }

    pub fn decision(&mut self, kind: DecisionKind, now: u64, offset: i32) -> bool {
        if !self.cfg.enabled {
            return false;
        }
        self.ledger.count(day::day_of(now, offset), kind);
        true
    }

    /// A pomodoro break completed: a watering, and the stretch at the
    /// screen starts over.
    pub fn break_done(&mut self, now: u64, offset: i32) -> bool {
        self.moved(now, offset);
        self.today(now, offset, |d| d.breaks += 1)
    }

    pub fn water(&mut self, now: u64, offset: i32) -> bool {
        self.today(now, offset, |d| d.water_refills += 1)
    }

    /// A stretch: a watering, and the stretch at the screen starts over.
    pub fn stretch(&mut self, now: u64, offset: i32) -> bool {
        self.moved(now, offset);
        self.today(now, offset, |d| d.stretch_refills += 1)
    }

    fn moved(&mut self, now: u64, offset: i32) {
        if self.cfg.enabled && self.screen_since.is_some() {
            self.flush(now, offset);
            self.stretch_since = Some(now);
        }
    }

    pub fn app_switch(&mut self, now: u64, offset: i32) -> bool {
        self.today(now, offset, |d| d.app_switches += 1)
    }

    /// The panel opened: today's screen time so far is written down, so a
    /// quit loses little of it.
    pub fn panel_opened(&mut self, now: u64, offset: i32) -> bool {
        self.cfg.enabled && self.flush(now, offset)
    }

    /// Today as Markdown for the user's diary, or `None` while off.
    pub fn diary(&self, now: u64, offset: i32) -> Option<String> {
        if !self.cfg.enabled {
            return None;
        }
        let today = day::day_of(now, offset);
        let mut d = self.ledger.get(today).cloned().unwrap_or_default();
        if let Some(since) = self.screen_since {
            d.screen_ms += now.saturating_sub(since);
        }
        Some(diary::markdown(today, &d))
    }

    pub fn view(&self, now: u64, offset: i32, office: &DayConfig) -> Option<WellnessView> {
        if !self.cfg.enabled {
            return None;
        }
        let today = day::day_of(now, offset);
        let d = self.ledger.get(today).cloned().unwrap_or_default();
        let prompt = d
            .prompt
            .filter(|_| self.cfg.morning)
            .and_then(|i| PROMPTS.get(usize::from(i)))
            .map(|p| PromptView {
                theme: p.theme,
                label: p.theme.label().into(),
                text: p.text.into(),
            });
        let today_view = TodayView {
            day_ms: day::day_start_ms(today, offset),
            bookend: self.bookend(now, offset, office),
            prompt,
            intention: d.intention.clone(),
            mood_am: d.mood_am,
            mood_pm: d.mood_pm,
            review: d.review.clone(),
            questions: REVIEW_QUESTIONS.iter().map(|q| q.to_string()).collect(),
            screen_ms: d.screen_ms,
            screen_since_ms: self.screen_since,
            longest_stretch_ms: d.longest_stretch_ms,
            breaks: d.breaks,
            water_refills: d.water_refills,
            stretch_refills: d.stretch_refills,
            decisions: d.decisions,
            decisions_total: d.decisions.total(),
            app_switches: d.app_switches,
            waterings: d.waterings(),
            plant_stage: d.plant_stage(),
        };
        let week = self
            .ledger
            .range(today, WEEK_DAYS)
            .into_iter()
            .map(|(n, d)| WeekDay {
                day_ms: day::day_start_ms(n, offset),
                plant_stage: d.plant_stage(),
                mood: d.mood(),
                decisions: d.decisions.total(),
                screen_ms: d.screen_ms,
            })
            .collect();
        let days: Vec<WellnessDay> = self
            .ledger
            .range(today, SERIES_DAYS)
            .into_iter()
            .map(|(_, d)| d)
            .collect();
        let (series, insights) = if self.cfg.analytics {
            (series(&days), insights::insights(&days))
        } else {
            (Vec::new(), Vec::new())
        };
        Some(WellnessView {
            today: today_view,
            week,
            series,
            insights,
        })
    }
}

/// The metrics of the analytics view.
fn series(days: &[WellnessDay]) -> Vec<Series> {
    type Metric = (
        &'static str,
        &'static str,
        &'static str,
        fn(&WellnessDay) -> u32,
    );
    let metrics: [Metric; 7] = [
        ("screen", "Screen time", "min", |d| {
            (d.screen_ms / 60_000) as u32
        }),
        ("stretch", "Longest stretch", "min", |d| {
            (d.longest_stretch_ms / 60_000) as u32
        }),
        ("breaks", "Breaks", "", |d| d.breaks),
        ("refills", "Water and stretch", "", |d| {
            d.water_refills + d.stretch_refills
        }),
        ("decisions", "Decisions in the notch", "", |d| {
            d.decisions.total()
        }),
        ("switches", "App switches", "", |d| d.app_switches),
        ("mood", "Mood", "/5", |d| u32::from(d.mood().unwrap_or(0))),
    ];
    metrics
        .iter()
        .map(|(metric, label, unit, f)| {
            let values: Vec<u32> = days.iter().map(f).collect();
            let counted: Vec<u32> = days
                .iter()
                .zip(&values)
                .filter(|(d, v)| d.has_data() && (*metric != "mood" || **v > 0))
                .map(|(_, v)| *v)
                .collect();
            let average = if counted.is_empty() {
                0.0
            } else {
                let avg = f64::from(counted.iter().sum::<u32>()) / counted.len() as f64;
                (avg * 10.0).round() / 10.0
            };
            Series {
                metric: (*metric).into(),
                label: (*label).into(),
                unit: (*unit).into(),
                values,
                average,
            }
        })
        .collect()
}

#[cfg(test)]
mod tests;
