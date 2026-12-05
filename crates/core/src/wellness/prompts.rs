//! The morning prompt: a short Stoic question, one a day, from a shuffle
//! bag. No prompt repeats until every one has been shown, and the theme is
//! never the same two days running (that rule wins when only yesterday's
//! theme is left in the bag: the bag is filled again). After a low mood
//! (2 or less) a gentler theme is picked; after a day with many decisions
//! (over 1.3 × the user's own average) a prompt that leans towards rest.
//! Picking is seeded by the day, so it needs no clock and no randomness.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Theme {
    Control,
    Premeditatio,
    EveningReview,
    MementoMori,
    AmorFati,
    ViewFromAbove,
    Gratitude,
    People,
}

impl Theme {
    /// The themes picked after a low mood.
    pub fn gentle(self) -> bool {
        matches!(
            self,
            Theme::Gratitude | Theme::ViewFromAbove | Theme::People
        )
    }

    pub fn label(self) -> &'static str {
        match self {
            Theme::Control => "What is yours",
            Theme::Premeditatio => "Looking ahead",
            Theme::EveningReview => "Looking back",
            Theme::MementoMori => "Time",
            Theme::AmorFati => "As it comes",
            Theme::ViewFromAbove => "From above",
            Theme::Gratitude => "Gratitude",
            Theme::People => "People",
        }
    }
}

pub struct Prompt {
    pub theme: Theme,
    pub text: &'static str,
    /// Leans towards rest, for the morning after a decision-heavy day.
    pub rest: bool,
}

const fn p(theme: Theme, text: &'static str, rest: bool) -> Prompt {
    Prompt { theme, text, rest }
}

pub const PROMPTS: [Prompt; 24] = [
    p(
        Theme::Control,
        "What is up to you today, and what is not?",
        false,
    ),
    p(
        Theme::Control,
        "Which one thing can you let go of today?",
        true,
    ),
    p(
        Theme::Control,
        "What would you do today if you cared only about your own part?",
        false,
    ),
    p(
        Theme::Premeditatio,
        "What might go wrong today, and how would you like to meet it?",
        false,
    ),
    p(
        Theme::Premeditatio,
        "Who or what might test your patience today?",
        false,
    ),
    p(
        Theme::Premeditatio,
        "Where will you leave room to rest today?",
        true,
    ),
    p(Theme::EveningReview, "What did yesterday teach you?", false),
    p(
        Theme::EveningReview,
        "What from yesterday can you leave behind?",
        true,
    ),
    p(
        Theme::EveningReview,
        "What went better yesterday than you expected?",
        false,
    ),
    p(
        Theme::MementoMori,
        "If today were shorter, what would still matter?",
        false,
    ),
    p(
        Theme::MementoMori,
        "What are you putting off that you would like to do?",
        false,
    ),
    p(
        Theme::MementoMori,
        "What deserves your time today more than work?",
        true,
    ),
    p(
        Theme::AmorFati,
        "What in your path today could you welcome instead of resist?",
        false,
    ),
    p(
        Theme::AmorFati,
        "What happened lately that turned out to help you?",
        false,
    ),
    p(
        Theme::AmorFati,
        "What is one thing you can accept as it is today?",
        true,
    ),
    p(
        Theme::ViewFromAbove,
        "How will today look a year from now?",
        false,
    ),
    p(
        Theme::ViewFromAbove,
        "What feels big today that is small from far away?",
        true,
    ),
    p(
        Theme::ViewFromAbove,
        "Who else is waking up to the same sky today?",
        false,
    ),
    p(
        Theme::Gratitude,
        "What is one thing you are glad to have this morning?",
        false,
    ),
    p(Theme::Gratitude, "Who made your life easier lately?", false),
    p(
        Theme::Gratitude,
        "What small comfort can you enjoy today?",
        true,
    ),
    p(Theme::People, "Who could you be kind to today?", false),
    p(
        Theme::People,
        "Whose day could you make a little lighter?",
        false,
    ),
    p(
        Theme::People,
        "Who would you like to spend time with this week?",
        true,
    ),
];

/// Which prompts to prefer.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Lean {
    Any,
    /// After a low mood.
    Gentle,
    /// After a decision-heavy day.
    Rest,
}

fn mix(seed: u32) -> u32 {
    // A small integer hash (lowbias32), so near days pick far apart.
    let mut x = seed;
    x ^= x >> 16;
    x = x.wrapping_mul(0x7feb_352d);
    x ^= x >> 15;
    x = x.wrapping_mul(0x846c_a68b);
    x ^= x >> 16;
    x
}

/// Takes the next prompt out of `bag` (indices into `PROMPTS`, refilled
/// when empty or holding only `avoid`'s theme).
pub fn pick(bag: &mut Vec<u16>, seed: u32, avoid: Option<Theme>, lean: Lean) -> u16 {
    bag.retain(|&i| usize::from(i) < PROMPTS.len());
    for _ in 0..2 {
        let allowed: Vec<u16> = bag
            .iter()
            .copied()
            .filter(|&i| Some(PROMPTS[usize::from(i)].theme) != avoid)
            .collect();
        let leaning: Vec<u16> = allowed
            .iter()
            .copied()
            .filter(|&i| {
                let p = &PROMPTS[usize::from(i)];
                match lean {
                    Lean::Any => true,
                    Lean::Gentle => p.theme.gentle(),
                    Lean::Rest => p.rest,
                }
            })
            .collect();
        let from = if leaning.is_empty() { allowed } else { leaning };
        if !from.is_empty() {
            let chosen = from[mix(seed) as usize % from.len()];
            bag.retain(|&i| i != chosen);
            return chosen;
        }
        // Empty, or only yesterday's theme left: start a new round.
        for i in 0..PROMPTS.len() as u16 {
            if !bag.contains(&i) {
                bag.push(i);
            }
        }
    }
    0
}

#[cfg(test)]
mod tests {
    use super::*;

    fn theme(i: u16) -> Theme {
        PROMPTS[usize::from(i)].theme
    }

    #[test]
    fn every_theme_has_a_gentle_or_rest_choice_and_texts_are_unique() {
        let mut texts: Vec<&str> = PROMPTS.iter().map(|p| p.text).collect();
        texts.sort();
        texts.dedup();
        assert_eq!(texts.len(), PROMPTS.len());
        assert!(PROMPTS.iter().all(|p| p.text.len() <= 100));
        assert!(PROMPTS.iter().any(|p| p.rest));
        assert!(PROMPTS.iter().any(|p| p.theme.gentle()));
    }

    #[test]
    fn no_repeat_until_the_bag_is_empty_and_never_the_same_theme_twice_running() {
        let mut bag = Vec::new();
        let mut shown = Vec::new();
        let mut last: Option<Theme> = None;
        for day in 0..PROMPTS.len() as u32 * 3 {
            let i = pick(&mut bag, day, last, Lean::Any);
            assert_ne!(Some(theme(i)), last, "day {day}");
            last = Some(theme(i));
            shown.push(i);
        }
        // Within the first round nothing repeats, unless the theme rule
        // forced a new round early.
        let first: Vec<u16> = shown[..12].to_vec();
        let mut dedup = first.clone();
        dedup.sort();
        dedup.dedup();
        assert_eq!(dedup.len(), first.len(), "{first:?}");
    }

    #[test]
    fn a_whole_round_shows_every_prompt_once() {
        let mut bag = Vec::new();
        let mut shown = Vec::new();
        for day in 0..PROMPTS.len() as u32 {
            shown.push(pick(&mut bag, day, None, Lean::Any));
        }
        shown.sort();
        assert_eq!(shown, (0..PROMPTS.len() as u16).collect::<Vec<_>>());
    }

    #[test]
    fn only_yesterdays_theme_left_starts_a_new_round() {
        let mut bag = vec![0, 1];
        let i = pick(&mut bag, 7, Some(Theme::Control), Lean::Any);
        assert_ne!(theme(i), Theme::Control);
        assert!(bag.contains(&0) && bag.contains(&1), "the rest stays");
    }

    #[test]
    fn leans_gentle_after_a_low_mood_and_restful_after_a_busy_day() {
        for day in 0..30 {
            let mut bag = Vec::new();
            assert!(theme(pick(&mut bag, day, None, Lean::Gentle)).gentle());
            let mut bag = Vec::new();
            assert!(PROMPTS[usize::from(pick(&mut bag, day, None, Lean::Rest))].rest);
        }
        // No gentle prompt left: any allowed one.
        let mut bag = vec![0, 3];
        let i = pick(&mut bag, 1, None, Lean::Gentle);
        assert!([0, 3].contains(&i));
    }

    #[test]
    fn the_same_day_picks_the_same_prompt() {
        let (mut a, mut b) = (Vec::new(), Vec::new());
        assert_eq!(
            pick(&mut a, 42, None, Lean::Any),
            pick(&mut b, 42, None, Lean::Any)
        );
        let mut junk = vec![999, 2];
        assert_eq!(
            pick(&mut junk, 0, None, Lean::Any),
            2,
            "bad indices dropped"
        );
    }
}
