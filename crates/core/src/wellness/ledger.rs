//! What one day held: counts only, plus the user's own check-in and
//! review. Keyed by the Day progress day (it turns over at 03:00, D1), kept
//! for `RETAIN_DAYS` (D8). App switches are a count; which apps were used
//! is never stored (D4).

use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

use super::garden;

/// Days of history kept, like analytics.
pub const RETAIN_DAYS: u32 = 90;

/// Decisions the user made in the notch (D3). An approval that expired
/// on its own is not one.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct Decisions {
    pub allow: u32,
    pub deny: u32,
    pub pass: u32,
    /// `AskUserQuestion` forms answered.
    pub answers: u32,
    /// Plans (`ExitPlanMode`) allowed or denied.
    pub plans: u32,
}

impl Decisions {
    pub fn total(&self) -> u32 {
        self.allow + self.deny + self.pass + self.answers + self.plans
    }
}

/// Which decision it was.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DecisionKind {
    Allow,
    Deny,
    Pass,
    Answer,
    Plan,
}

/// The evening's answer: which of `REVIEW_QUESTIONS` and what was written.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Review {
    pub question: u8,
    pub text: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct WellnessDay {
    /// Screen time counted so far (the screen on and the user not away).
    pub screen_ms: u64,
    /// The longest time at the screen without a break, a stretch or the
    /// screen going away.
    pub longest_stretch_ms: u64,
    /// Pomodoro breaks completed (not skipped).
    pub breaks: u32,
    pub water_refills: u32,
    pub stretch_refills: u32,
    pub decisions: Decisions,
    pub app_switches: u32,
    pub mood_am: Option<u8>,
    pub mood_pm: Option<u8>,
    pub intention: Option<String>,
    pub review: Option<Review>,
    /// "Skip tonight" / "Not today": the bookend is not asked again.
    pub skipped_am: bool,
    pub skipped_pm: bool,
    /// The prompt shown this morning (an index into `prompts::PROMPTS`).
    pub prompt: Option<u16>,
}

impl WellnessDay {
    /// Things that water today's plant: a completed break, a refill, a
    /// saved check-in or review.
    pub fn waterings(&self) -> u32 {
        self.breaks
            + self.water_refills
            + self.stretch_refills
            + u32::from(self.mood_am.is_some() || self.intention.is_some())
            + u32::from(self.mood_pm.is_some() || self.review.is_some())
    }

    pub fn plant_stage(&self) -> u8 {
        garden::stage(self.waterings())
    }

    /// The day's mood: the evening's if given, else the morning's.
    pub fn mood(&self) -> Option<u8> {
        self.mood_pm.or(self.mood_am)
    }

    /// Anything at all was recorded.
    pub fn has_data(&self) -> bool {
        *self
            != WellnessDay {
                prompt: self.prompt,
                ..WellnessDay::default()
            }
    }
}

/// Days by number (`day::day_of`).
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(transparent)]
pub struct Ledger {
    days: BTreeMap<u32, WellnessDay>,
}

impl Ledger {
    pub fn get(&self, day: u32) -> Option<&WellnessDay> {
        self.days.get(&day)
    }

    /// The entry for `day`, made if needed; older days are dropped.
    pub fn day_mut(&mut self, day: u32) -> &mut WellnessDay {
        self.prune(day);
        self.days.entry(day).or_default()
    }

    pub fn prune(&mut self, today: u32) {
        let oldest = today.saturating_sub(RETAIN_DAYS - 1);
        self.days.retain(|&d, _| d >= oldest);
    }

    /// Every day kept, oldest first.
    pub fn days(&self) -> impl Iterator<Item = (u32, &WellnessDay)> {
        self.days.iter().map(|(d, w)| (*d, w))
    }

    pub fn clear(&mut self) {
        self.days.clear();
    }

    pub fn is_empty(&self) -> bool {
        self.days.values().all(|d| !d.has_data())
    }

    /// `n` days ending with `last`, oldest first; a missing day is empty.
    pub fn range(&self, last: u32, n: u32) -> Vec<(u32, WellnessDay)> {
        (0..n)
            .rev()
            .filter_map(|back| last.checked_sub(back))
            .map(|d| (d, self.days.get(&d).cloned().unwrap_or_default()))
            .collect()
    }

    pub fn count(&mut self, day: u32, kind: DecisionKind) {
        let d = &mut self.day_mut(day).decisions;
        match kind {
            DecisionKind::Allow => d.allow += 1,
            DecisionKind::Deny => d.deny += 1,
            DecisionKind::Pass => d.pass += 1,
            DecisionKind::Answer => d.answers += 1,
            DecisionKind::Plan => d.plans += 1,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn keeps_ninety_days() {
        let mut l = Ledger::default();
        l.day_mut(100).breaks = 1;
        l.day_mut(150).breaks = 1;
        assert!(l.get(100).is_some());
        l.day_mut(189);
        assert!(l.get(100).is_some(), "89 days back is kept");
        l.day_mut(190);
        assert!(l.get(100).is_none(), "90 days back is gone");
        assert!(l.get(150).is_some());
    }

    #[test]
    fn decisions_are_counted_by_kind() {
        let mut l = Ledger::default();
        for k in [
            DecisionKind::Allow,
            DecisionKind::Allow,
            DecisionKind::Deny,
            DecisionKind::Pass,
            DecisionKind::Answer,
            DecisionKind::Plan,
        ] {
            l.count(5, k);
        }
        let d = l.get(5).unwrap().decisions;
        assert_eq!(
            (d.allow, d.deny, d.pass, d.answers, d.plans),
            (2, 1, 1, 1, 1)
        );
        assert_eq!(d.total(), 6);
    }

    #[test]
    fn waterings_and_moods() {
        let mut d = WellnessDay::default();
        assert!(!d.has_data());
        d.prompt = Some(3);
        assert!(!d.has_data(), "a prompt shown is not data");
        d.breaks = 2;
        d.water_refills = 1;
        d.intention = Some("Walk at lunch".into());
        assert_eq!(d.waterings(), 4);
        d.mood_am = Some(2);
        assert_eq!(d.waterings(), 4, "the check-in counts once");
        assert_eq!(d.mood(), Some(2));
        d.mood_pm = Some(4);
        assert_eq!(d.mood(), Some(4));
        assert_eq!(d.waterings(), 5);
        assert!(d.has_data());
    }

    #[test]
    fn a_range_fills_missing_days() {
        let mut l = Ledger::default();
        l.day_mut(10).breaks = 3;
        let r = l.range(11, 3);
        assert_eq!(r.iter().map(|(d, _)| *d).collect::<Vec<_>>(), [9, 10, 11]);
        assert_eq!(r[1].1.breaks, 3);
        assert_eq!(l.range(1, 3).len(), 2, "no days before 0");
    }
}
