//! Rule-based suggestions. Each says why it shows and where the idea comes
//! from, is phrased as an invitation, and never scores or judges (D6).
//! Nothing shows before `MIN_DAYS` days have any data.

use serde::{Deserialize, Serialize};

use super::ledger::WellnessDay;

/// Days with data before any rule speaks.
pub const MIN_DAYS: usize = 5;
/// Sitting longer than this in one go counts as a long stretch.
pub const LONG_STRETCH_MS: u64 = 90 * 60_000;
/// Long stretches on this many of the last 7 days make the rule speak.
pub const LONG_STRETCH_DAYS: usize = 3;
/// A day with more decisions than this times the user's average.
pub const HEAVY_FACTOR: f64 = 1.3;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum InsightKind {
    /// Something to try.
    Suggestion,
    /// Only something noticed, no advice.
    Noticed,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Insight {
    pub id: String,
    pub kind: InsightKind,
    pub text: String,
    pub why: String,
    pub source: String,
}

pub fn hours(ms: u64) -> String {
    let tenths = (ms + 180_000) / 360_000;
    format!("{}.{} h", tenths / 10, tenths % 10)
}

/// The insights for `days` (oldest first, the last one today; up to 14).
pub fn insights(days: &[WellnessDay]) -> Vec<Insight> {
    let with_data: Vec<&WellnessDay> = days.iter().filter(|d| d.has_data()).collect();
    if with_data.len() < MIN_DAYS {
        return Vec::new();
    }
    let mut out = Vec::new();

    let week = &days[days.len().saturating_sub(7)..];
    let long = week
        .iter()
        .filter(|d| d.longest_stretch_ms > LONG_STRETCH_MS)
        .count();
    if long >= LONG_STRETCH_DAYS {
        out.push(Insight {
            id: "long_sitting".into(),
            kind: InsightKind::Suggestion,
            text: "Try standing up for a minute every 30 to 60 minutes.".into(),
            why: format!(
                "On {long} of the last 7 days you were at the screen for over 90 minutes in one go."
            ),
            source: "Dunstan et al., Diabetes Care 2012".into(),
        });
    }

    // Yesterday against the days before it.
    if let Some((yesterday, before)) = days.split_last().and_then(|(_, rest)| rest.split_last()) {
        let prior: Vec<u32> = before
            .iter()
            .filter(|d| d.has_data())
            .map(|d| d.decisions.total())
            .collect();
        let n = yesterday.decisions.total();
        if !prior.is_empty() {
            let avg = f64::from(prior.iter().sum::<u32>()) / prior.len() as f64;
            if avg > 0.0 && f64::from(n) > HEAVY_FACTOR * avg {
                out.push(Insight {
                    id: "decision_heavy".into(),
                    kind: InsightKind::Suggestion,
                    text: "Try answering approvals in one batch during a focus session.".into(),
                    why: format!(
                        "Yesterday you made {n} decisions in the notch; your average is {avg:.0}."
                    ),
                    source: "Your own data".into(),
                });
            }
        }
    }

    let (best, rest): (Vec<&&WellnessDay>, Vec<&&WellnessDay>) = with_data
        .iter()
        .filter(|d| d.mood().is_some())
        .partition(|d| d.mood().unwrap_or(0) >= 4);
    if best.len() >= 2 && rest.len() >= 2 {
        let avg = |v: &[&&WellnessDay]| v.iter().map(|d| d.screen_ms).sum::<u64>() / v.len() as u64;
        out.push(Insight {
            id: "mood_screen".into(),
            kind: InsightKind::Noticed,
            text: format!(
                "On your best-mood days you were at the screen about {}, on the others about {}.",
                hours(avg(&best)),
                hours(avg(&rest))
            ),
            why: format!(
                "{} days with a mood of 4 or 5, {} with less.",
                best.len(),
                rest.len()
            ),
            source: "Your own data".into(),
        });
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    const MIN: u64 = 60_000;

    fn day(screen_min: u64, stretch_min: u64, decisions: u32, mood: Option<u8>) -> WellnessDay {
        let mut d = WellnessDay {
            screen_ms: screen_min * MIN,
            longest_stretch_ms: stretch_min * MIN,
            mood_pm: mood,
            ..WellnessDay::default()
        };
        d.decisions.allow = decisions;
        d
    }

    fn ids(v: &[Insight]) -> Vec<&str> {
        v.iter().map(|i| i.id.as_str()).collect()
    }

    #[test]
    fn nothing_before_five_days_of_data() {
        let mut days = vec![WellnessDay::default(); 10];
        for d in days.iter_mut().skip(6) {
            *d = day(300, 120, 50, Some(5));
        }
        assert!(insights(&days).is_empty(), "four days");
        days[5] = day(300, 120, 50, Some(1));
        assert!(!insights(&days).is_empty(), "five days");
    }

    #[test]
    fn long_sitting_needs_three_of_the_last_seven_days() {
        let mut days = vec![day(300, 60, 10, None); 7];
        days[1].longest_stretch_ms = 91 * MIN;
        days[3].longest_stretch_ms = 120 * MIN;
        assert!(!ids(&insights(&days)).contains(&"long_sitting"));
        days[6].longest_stretch_ms = 90 * MIN;
        assert!(
            !ids(&insights(&days)).contains(&"long_sitting"),
            "90 is not over 90"
        );
        days[6].longest_stretch_ms = 95 * MIN;
        let all = insights(&days);
        let i = all.iter().find(|i| i.id == "long_sitting").unwrap();
        assert_eq!(i.kind, InsightKind::Suggestion);
        assert!(i.why.contains("3 of the last 7"));
        assert!(i.source.contains("Dunstan"));
        // A long stretch eight days back no longer counts.
        let mut older = vec![day(300, 120, 10, None)];
        older.extend(vec![day(300, 60, 10, None); 7]);
        older[7].longest_stretch_ms = 100 * MIN;
        older[6].longest_stretch_ms = 100 * MIN;
        assert!(!ids(&insights(&older)).contains(&"long_sitting"));
    }

    #[test]
    fn a_decision_heavy_yesterday_against_the_users_own_average() {
        let mut days = vec![day(300, 30, 10, None); 8];
        days[6] = day(300, 30, 13, None);
        assert!(
            !ids(&insights(&days)).contains(&"decision_heavy"),
            "1.3 × is not over"
        );
        days[6] = day(300, 30, 14, None);
        let all = insights(&days);
        let i = all.iter().find(|i| i.id == "decision_heavy").unwrap();
        assert!(i.why.contains("14 decisions"));
        assert!(i.why.contains("average is 10"));
        assert_eq!(i.source, "Your own data");
        // Today's count does not matter.
        days[6] = day(300, 30, 10, None);
        days[7] = day(300, 30, 99, None);
        assert!(!ids(&insights(&days)).contains(&"decision_heavy"));
    }

    #[test]
    fn best_mood_days_are_only_noticed() {
        let days = vec![
            day(240, 30, 0, Some(5)),
            day(300, 30, 0, Some(4)),
            day(420, 30, 0, Some(2)),
            day(480, 30, 0, Some(3)),
            day(400, 30, 0, None),
        ];
        let all = insights(&days);
        let i = all.iter().find(|i| i.id == "mood_screen").unwrap();
        assert_eq!(i.kind, InsightKind::Noticed);
        assert!(i.text.contains("4.5 h"), "{}", i.text);
        assert!(i.text.contains("7.5 h"), "{}", i.text);
        // One best day is not enough.
        let mut few = days.clone();
        few[1].mood_pm = Some(3);
        assert!(!ids(&insights(&few)).contains(&"mood_screen"));
    }

    #[test]
    fn no_judging_words() {
        let days = vec![day(600, 200, 40, Some(1)); 14];
        for i in insights(&days) {
            let all = format!("{} {}", i.text, i.why).to_lowercase();
            for word in ["too ", "should", "must", "bad", "score", "overtime"] {
                assert!(!all.contains(word), "{word} in {all}");
            }
        }
    }

    #[test]
    fn hours_round_to_a_tenth() {
        assert_eq!(hours(0), "0.0 h");
        assert_eq!(hours(4 * 3_600_000 + 30 * MIN), "4.5 h");
        assert_eq!(hours(3 * MIN), "0.1 h");
    }
}
