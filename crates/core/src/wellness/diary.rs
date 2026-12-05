//! Today as a Markdown block, for "Copy for Notion" (D5). It goes only to
//! the pasteboard, at the user's click; nothing is sent anywhere.

use super::insights::hours;
use super::ledger::WellnessDay;
use super::prompts::PROMPTS;
use super::REVIEW_QUESTIONS;

/// Year, month, day of day number `day` since 1970-01-01 (Howard
/// Hinnant's civil-from-days).
pub fn civil(day: u32) -> (i64, u32, u32) {
    let z = i64::from(day) + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = (doy - (153 * mp + 2) / 5 + 1) as u32;
    let m = if mp < 10 { mp + 3 } else { mp - 9 } as u32;
    let y = yoe + era * 400 + i64::from(m <= 2);
    (y, m, d)
}

pub fn markdown(day: u32, d: &WellnessDay) -> String {
    let (y, m, dd) = civil(day);
    let mut out = vec![format!("## {y:04}-{m:02}-{dd:02}")];
    let mood = |m: Option<u8>| m.map(|m| format!(" · mood {m}/5")).unwrap_or_default();
    if d.mood_am.is_some() || d.intention.is_some() {
        out.push(String::new());
        out.push(format!("**Morning**{}", mood(d.mood_am)));
        if let Some(p) = d.prompt.and_then(|i| PROMPTS.get(usize::from(i))) {
            out.push(format!("> {}", p.text));
        }
        if let Some(text) = &d.intention {
            out.push(format!("Intention: {text}"));
        }
    }
    if d.mood_pm.is_some() || d.review.is_some() {
        out.push(String::new());
        out.push(format!("**Evening**{}", mood(d.mood_pm)));
        if let Some(r) = &d.review {
            let q = REVIEW_QUESTIONS
                .get(usize::from(r.question))
                .copied()
                .unwrap_or("");
            out.push(format!("*{q}*"));
            out.extend(r.text.lines().map(str::to_string));
        }
    }
    out.push(String::new());
    out.push(format!(
        "**Today, plainly**: {} at the screen · longest stretch {} · {} breaks · {} refills · {} decisions in the notch · {} app switches",
        hours(d.screen_ms),
        hours(d.longest_stretch_ms),
        d.breaks,
        d.water_refills + d.stretch_refills,
        d.decisions.total(),
        d.app_switches
    ));
    out.join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::wellness::Review;

    #[test]
    fn civil_dates() {
        assert_eq!(civil(0), (1970, 1, 1));
        assert_eq!(civil(20_773), (2026, 11, 16));
        assert_eq!(civil(11_016), (2000, 2, 29));
    }

    #[test]
    fn a_full_day() {
        let mut d = WellnessDay {
            screen_ms: 6 * 3_600_000,
            longest_stretch_ms: 90 * 60_000,
            breaks: 3,
            water_refills: 2,
            stretch_refills: 1,
            mood_am: Some(4),
            mood_pm: Some(3),
            intention: Some("Walk at lunch".into()),
            review: Some(Review {
                question: 0,
                text: "Shipped it\nLunch outside".into(),
            }),
            prompt: Some(0),
            ..WellnessDay::default()
        };
        d.decisions.allow = 12;
        let md = markdown(20_773, &d);
        assert!(md.starts_with("## 2026-11-16"));
        assert!(md.contains("**Morning** · mood 4/5"));
        assert!(md.contains(&format!("> {}", PROMPTS[0].text)));
        assert!(md.contains("Intention: Walk at lunch"));
        assert!(md.contains("*What did I do well today?*\nShipped it\nLunch outside"));
        assert!(md.contains("6.0 h at the screen"));
        assert!(md.contains("12 decisions in the notch"));
        assert!(md.contains("3 refills"));
    }

    #[test]
    fn an_empty_day_has_only_the_facts() {
        let md = markdown(0, &WellnessDay::default());
        assert!(!md.contains("Morning"));
        assert!(!md.contains("Evening"));
        assert!(md.contains("Today, plainly"));
    }
}
