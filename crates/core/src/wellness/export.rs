//! The wellness history as CSV (D9): one row per day that has anything,
//! oldest first. What the user wrote (intention, review) is included only
//! when they ask for it. The file goes only where the user saves it.

use crate::csv::{date, row};

use super::ledger::Ledger;
use super::REVIEW_QUESTIONS;

const COUNTS: [&str; 15] = [
    "date",
    "screen_minutes",
    "longest_stretch_minutes",
    "breaks",
    "water_refills",
    "stretch_refills",
    "decisions",
    "allow",
    "deny",
    "pass",
    "answers",
    "plans",
    "app_switches",
    "mood_morning",
    "mood_evening",
];
const TEXT: [&str; 3] = ["intention", "review_question", "review"];

fn opt(v: Option<u8>) -> String {
    v.map(|m| m.to_string()).unwrap_or_default()
}

pub fn csv(ledger: &Ledger, include_text: bool) -> String {
    let mut header: Vec<&str> = COUNTS.to_vec();
    if include_text {
        header.extend(TEXT);
    }
    let mut out = row(&header);
    for (day, d) in ledger.days().filter(|(_, d)| d.has_data()) {
        let mut f = vec![
            date(day),
            (d.screen_ms / 60_000).to_string(),
            (d.longest_stretch_ms / 60_000).to_string(),
            d.breaks.to_string(),
            d.water_refills.to_string(),
            d.stretch_refills.to_string(),
            d.decisions.total().to_string(),
            d.decisions.allow.to_string(),
            d.decisions.deny.to_string(),
            d.decisions.pass.to_string(),
            d.decisions.answers.to_string(),
            d.decisions.plans.to_string(),
            d.app_switches.to_string(),
            opt(d.mood_am),
            opt(d.mood_pm),
        ];
        if include_text {
            let review = d.review.as_ref();
            f.push(d.intention.clone().unwrap_or_default());
            f.push(
                review
                    .and_then(|r| REVIEW_QUESTIONS.get(usize::from(r.question)))
                    .map(|q| q.to_string())
                    .unwrap_or_default(),
            );
            f.push(review.map(|r| r.text.clone()).unwrap_or_default());
        }
        out.push_str(&row(&f));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::wellness::ledger::{DecisionKind, Review};

    fn ledger() -> Ledger {
        let mut l = Ledger::default();
        let d = l.day_mut(20_773);
        d.screen_ms = 125 * 60_000 + 59_999;
        d.breaks = 2;
        d.mood_am = Some(4);
        d.intention = Some("=ship, \"calmly\"".into());
        d.review = Some(Review {
            question: 2,
            text: "tea\nfriends".into(),
        });
        l.count(20_773, DecisionKind::Allow);
        l.count(20_773, DecisionKind::Plan);
        // A day with nothing recorded is left out.
        l.day_mut(20_774);
        l
    }

    #[test]
    fn counts_only_by_default() {
        let out = csv(&ledger(), false);
        let lines: Vec<&str> = out.split("\r\n").collect();
        assert_eq!(lines[0], COUNTS.join(","));
        assert_eq!(lines[1], "2026-11-16,125,0,2,0,0,2,1,0,0,0,1,0,4,");
        assert_eq!(lines[2], "", "one day only, then the final CRLF");
        assert!(!out.contains("ship"), "no text unless asked for");
    }

    #[test]
    fn text_is_quoted_and_guarded_when_asked_for() {
        let out = csv(&ledger(), true);
        assert!(out.starts_with(&format!("{},{}\r\n", COUNTS.join(","), TEXT.join(","))));
        assert!(out.contains(
            ",\"'=ship, \"\"calmly\"\"\",What will I do differently tomorrow?,\"tea\nfriends\"\r\n"
        ));
    }

    #[test]
    fn an_empty_history_is_the_header_alone() {
        assert_eq!(csv(&Ledger::default(), true).matches("\r\n").count(), 1);
    }
}
