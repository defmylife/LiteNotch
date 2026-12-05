use super::*;

// Monday 2026-11-16 00:00 UTC.
const MONDAY: u64 = 1_794_787_200_000;
const HOUR: u64 = 3_600_000;
const MIN: u64 = 60_000;
const DAY: u32 = 20_773;

fn on() -> Wellness {
    let mut w = Wellness::default();
    w.set_config(
        WellnessConfig {
            enabled: true,
            ..WellnessConfig::default()
        },
        0,
        0,
    );
    w
}

fn office() -> DayConfig {
    DayConfig::default()
}

fn settle(w: &mut Wellness, at: u64, counting: bool) -> bool {
    w.settle(at, 0, counting, &office())
}

fn today(w: &Wellness, at: u64) -> TodayView {
    w.view(at, 0, &office()).unwrap().today
}

#[test]
fn off_by_default_counts_nothing_and_saves_nothing() {
    let mut w = Wellness::default();
    assert!(!settle(&mut w, MONDAY + 9 * HOUR, true));
    assert!(!w.decision(DecisionKind::Allow, MONDAY, 0));
    assert!(!w.mood(Slot::Am, 3, MONDAY, 0));
    assert!(!w.break_done(MONDAY, 0));
    assert!(!w.app_switch(MONDAY, 0));
    assert!(!w.prompt_next(MONDAY, 0));
    assert!(!w.panel_opened(MONDAY, 0));
    assert_eq!(w.view(MONDAY, 0, &office()), None);
    assert_eq!(w.diary(MONDAY, 0), None);
    assert_eq!(w.to_persisted(), None);
    assert_eq!(w.next_deadline(), None);
    assert!(WellnessConfig::default().is_default());
}

#[test]
fn screen_time_counts_on_presence_changes_only() {
    let mut w = on();
    settle(&mut w, MONDAY + 9 * HOUR, true);
    let before = w.view(MONDAY + 9 * HOUR, 0, &office());
    // Many settles while at the screen change nothing in the view.
    for m in 1..60 {
        settle(&mut w, MONDAY + 9 * HOUR + m * MIN, true);
    }
    assert_eq!(w.view(MONDAY + 9 * HOUR + 59 * MIN, 0, &office()), before);
    let t = today(&w, MONDAY + 9 * HOUR);
    assert_eq!(
        (t.screen_ms, t.screen_since_ms),
        (0, Some(MONDAY + 9 * HOUR))
    );
    // Away after two hours.
    assert!(settle(&mut w, MONDAY + 11 * HOUR, false));
    let t = today(&w, MONDAY + 11 * HOUR);
    assert_eq!(t.screen_ms, 2 * HOUR);
    assert_eq!(t.longest_stretch_ms, 2 * HOUR);
    assert_eq!(t.screen_since_ms, None);
    // Back for 30 minutes: more time, the longest stays.
    settle(&mut w, MONDAY + 12 * HOUR, true);
    settle(&mut w, MONDAY + 12 * HOUR + 30 * MIN, false);
    let t = today(&w, MONDAY + 13 * HOUR);
    assert_eq!(t.screen_ms, 2 * HOUR + 30 * MIN);
    assert_eq!(t.longest_stretch_ms, 2 * HOUR);
}

#[test]
fn a_break_or_a_stretch_ends_the_stretch_at_the_screen() {
    let mut w = on();
    settle(&mut w, MONDAY + 9 * HOUR, true);
    assert!(w.break_done(MONDAY + 10 * HOUR, 0));
    assert!(w.stretch(MONDAY + 10 * HOUR + 40 * MIN, 0));
    settle(&mut w, MONDAY + 11 * HOUR, false);
    let t = today(&w, MONDAY + 11 * HOUR);
    assert_eq!(t.screen_ms, 2 * HOUR);
    assert_eq!(t.longest_stretch_ms, HOUR);
    assert_eq!((t.breaks, t.stretch_refills), (1, 1));
    assert!(w.water(MONDAY + 11 * HOUR, 0));
    assert_eq!(today(&w, MONDAY + 11 * HOUR).water_refills, 1);
}

#[test]
fn the_day_turns_over_at_three_am() {
    let mut w = on();
    // At the screen from 23:00 Monday to 04:00 Tuesday.
    settle(&mut w, MONDAY + 23 * HOUR, true);
    w.decision(DecisionKind::Allow, MONDAY + 26 * HOUR, 0);
    assert_eq!(
        today(&w, MONDAY + 26 * HOUR).decisions.allow,
        1,
        "02:00 Tuesday is still Monday"
    );
    assert_eq!(w.next_deadline(), Some(MONDAY + 27 * HOUR));
    assert!(settle(&mut w, MONDAY + 27 * HOUR, true));
    let monday = w.ledger.get(DAY).unwrap();
    assert_eq!(monday.screen_ms, 4 * HOUR, "up to 03:00 is Monday's");
    assert_eq!(monday.decisions.allow, 1);
    settle(&mut w, MONDAY + 28 * HOUR, false);
    let tuesday = today(&w, MONDAY + 28 * HOUR);
    assert_eq!(tuesday.screen_ms, HOUR);
    assert_eq!(tuesday.decisions_total, 0);
    assert_eq!(tuesday.day_ms, MONDAY + 27 * HOUR);
}

#[test]
fn bookends_follow_office_hours_and_wake_at_their_edges() {
    let mut w = on();
    // Office hours 10–18: morning until 14:00, evening from 18:00.
    settle(&mut w, MONDAY + 8 * HOUR, true);
    assert_eq!(today(&w, MONDAY + 8 * HOUR).bookend, Bookend::Morning);
    assert_eq!(w.next_deadline(), Some(MONDAY + 14 * HOUR));
    settle(&mut w, MONDAY + 14 * HOUR, true);
    assert_eq!(today(&w, MONDAY + 14 * HOUR).bookend, Bookend::Day);
    assert_eq!(w.next_deadline(), Some(MONDAY + 18 * HOUR));
    settle(&mut w, MONDAY + 18 * HOUR, true);
    assert_eq!(today(&w, MONDAY + 18 * HOUR).bookend, Bookend::Evening);
    assert_eq!(w.next_deadline(), Some(MONDAY + 27 * HOUR));
    // A review or "Skip tonight" ends it.
    w.skip(Slot::Pm, MONDAY + 19 * HOUR, 0);
    assert_eq!(today(&w, MONDAY + 19 * HOUR).bookend, Bookend::Day);
    // Next morning a check-in ends the morning.
    settle(&mut w, MONDAY + 32 * HOUR, true);
    assert_eq!(today(&w, MONDAY + 32 * HOUR).bookend, Bookend::Morning);
    w.mood(Slot::Am, 4, MONDAY + 32 * HOUR, 0);
    assert_eq!(today(&w, MONDAY + 32 * HOUR).bookend, Bookend::Day);
}

#[test]
fn a_day_off_asks_nothing() {
    let mut w = on();
    let saturday = MONDAY + 5 * 24 * HOUR;
    settle(&mut w, saturday + 8 * HOUR, true);
    assert_eq!(today(&w, saturday + 8 * HOUR).bookend, Bookend::Day);
    settle(&mut w, saturday + 19 * HOUR, true);
    assert_eq!(today(&w, saturday + 19 * HOUR).bookend, Bookend::Day);
    // Still counted: the plant and the facts do not take the day off.
    w.water(saturday + 19 * HOUR, 0);
    assert_eq!(today(&w, saturday + 19 * HOUR).waterings, 1);
}

#[test]
fn bookends_can_be_turned_off_one_by_one() {
    let mut w = Wellness::default();
    w.set_config(
        WellnessConfig {
            enabled: true,
            morning: false,
            evening: false,
            analytics: false,
        },
        0,
        0,
    );
    settle(&mut w, MONDAY + 8 * HOUR, true);
    let v = w.view(MONDAY + 8 * HOUR, 0, &office()).unwrap();
    assert_eq!(v.today.bookend, Bookend::Day);
    assert_eq!(v.today.prompt, None);
    assert!(v.series.is_empty() && v.insights.is_empty());
    assert_eq!(today(&w, MONDAY + 20 * HOUR).bookend, Bookend::Day);
}

#[test]
fn check_in_and_review_text_is_cleaned_and_capped() {
    let mut w = on();
    settle(&mut w, MONDAY + 8 * HOUR, true);
    assert!(!w.mood(Slot::Am, 0, MONDAY, 0));
    assert!(!w.mood(Slot::Am, 6, MONDAY, 0));
    assert!(w.mood(Slot::Am, 5, MONDAY + 8 * HOUR, 0));
    w.intention("  Walk\nat \u{202E}lunch\t ", MONDAY + 8 * HOUR, 0);
    let t = today(&w, MONDAY + 8 * HOUR);
    assert_eq!(t.intention.as_deref(), Some("Walk at \u{FFFD}lunch"));
    w.intention(&"x".repeat(900), MONDAY + 8 * HOUR, 0);
    assert_eq!(
        today(&w, MONDAY + 8 * HOUR)
            .intention
            .unwrap()
            .chars()
            .count(),
        TEXT_CHARS
    );
    w.intention("   ", MONDAY + 8 * HOUR, 0);
    assert_eq!(today(&w, MONDAY + 8 * HOUR).intention, None);
    assert!(!w.review(3, "x", MONDAY + 19 * HOUR, 0));
    w.review(1, "one\n\ntwo\nthree", MONDAY + 19 * HOUR, 0);
    let r = today(&w, MONDAY + 19 * HOUR).review.unwrap();
    assert_eq!((r.question, r.text.as_str()), (1, "one\ntwo three"));
}

#[test]
fn a_prompt_each_morning_another_on_request_never_the_same_theme_two_days_running() {
    let mut w = on();
    let mut last: Option<Theme> = None;
    for n in 0..40u64 {
        let at = MONDAY + n * 24 * HOUR + 8 * HOUR;
        settle(&mut w, at, false);
        let p = today(&w, at).prompt.unwrap();
        assert_ne!(Some(p.theme), last, "day {n}");
        last = Some(p.theme);
        // Settling again keeps the same prompt.
        settle(&mut w, at + MIN, false);
        assert_eq!(today(&w, at + MIN).prompt.unwrap(), p);
    }
    let at = MONDAY + 40 * 24 * HOUR + 8 * HOUR;
    settle(&mut w, at, false);
    let first = today(&w, at).prompt.unwrap();
    assert!(w.prompt_next(at, 0));
    assert_ne!(today(&w, at).prompt.unwrap(), first);
}

#[test]
fn a_low_mood_leans_gentle_and_a_busy_day_restful() {
    let mut w = on();
    settle(&mut w, MONDAY + 20 * HOUR, false);
    w.mood(Slot::Pm, 1, MONDAY + 20 * HOUR, 0);
    settle(&mut w, MONDAY + 32 * HOUR, false);
    assert!(today(&w, MONDAY + 32 * HOUR).prompt.unwrap().theme.gentle());

    let mut w = on();
    for n in 0..6u64 {
        let at = MONDAY + n * 24 * HOUR + 12 * HOUR;
        settle(&mut w, at, false);
        let times = if n == 5 { 30 } else { 10 };
        for _ in 0..times {
            w.decision(DecisionKind::Allow, at, 0);
        }
    }
    let at = MONDAY + 6 * 24 * HOUR + 8 * HOUR;
    settle(&mut w, at, false);
    let i = w.ledger.get(DAY + 6).unwrap().prompt.unwrap();
    assert!(PROMPTS[usize::from(i)].rest);
}

#[test]
fn the_plant_grows_with_each_watering() {
    let mut w = on();
    settle(&mut w, MONDAY + 9 * HOUR, true);
    assert_eq!(today(&w, MONDAY + 9 * HOUR).plant_stage, 0);
    w.water(MONDAY + 9 * HOUR, 0);
    assert_eq!(today(&w, MONDAY + 9 * HOUR).plant_stage, 1);
    w.intention("Rest", MONDAY + 9 * HOUR, 0);
    w.break_done(MONDAY + 10 * HOUR, 0);
    w.stretch(MONDAY + 10 * HOUR, 0);
    w.water(MONDAY + 11 * HOUR, 0);
    w.review(0, "Fine", MONDAY + 19 * HOUR, 0);
    let t = today(&w, MONDAY + 19 * HOUR);
    assert_eq!((t.waterings, t.plant_stage), (6, garden::MAX_STAGE));
    // The next day starts from a seed again; yesterday stays grown.
    settle(&mut w, MONDAY + 33 * HOUR, true);
    let v = w.view(MONDAY + 33 * HOUR, 0, &office()).unwrap();
    assert_eq!(v.today.plant_stage, 0);
    assert_eq!(v.week.len(), WEEK_DAYS as usize);
    assert_eq!(v.week[5].plant_stage, garden::MAX_STAGE);
    assert_eq!(v.week[6].day_ms, MONDAY + 27 * HOUR);
}

#[test]
fn analytics_has_fourteen_days_per_metric_and_the_users_average() {
    let mut w = on();
    for n in 0..14u64 {
        let at = MONDAY + n * 24 * HOUR + 10 * HOUR;
        settle(&mut w, at, true);
        settle(&mut w, at + (n % 2 + 1) * HOUR, false);
        w.mood(Slot::Pm, if n % 2 == 0 { 2 } else { 4 }, at, 0);
    }
    let v = w
        .view(MONDAY + 13 * 24 * HOUR + 20 * HOUR, 0, &office())
        .unwrap();
    let screen = v.series.iter().find(|s| s.metric == "screen").unwrap();
    assert_eq!(screen.values.len(), SERIES_DAYS as usize);
    assert_eq!(screen.values[0], 60);
    assert_eq!(screen.values[1], 120);
    assert_eq!(screen.average, 90.0);
    let mood = v.series.iter().find(|s| s.metric == "mood").unwrap();
    assert_eq!(mood.average, 3.0);
    assert!(v.insights.iter().any(|i| i.id == "mood_screen"));
}

#[test]
fn saved_and_restored_and_kept_when_turned_off() {
    let mut w = on();
    settle(&mut w, MONDAY + 9 * HOUR, true);
    w.mood(Slot::Am, 3, MONDAY + 9 * HOUR, 0);
    let saved = w.to_persisted().unwrap();
    let json = serde_json::to_string(&saved).unwrap();
    let back: PersistedWellness = serde_json::from_str(&json).unwrap();
    assert_eq!(back, saved);
    let w2 = Wellness::from_persisted(
        WellnessConfig {
            enabled: true,
            ..WellnessConfig::default()
        },
        Some(back),
    );
    assert_eq!(today(&w2, MONDAY + 9 * HOUR).mood_am, Some(3));
    // Turned off: the screen time so far is kept, counting stops, and
    // the diary is still written so turning it off loses nothing.
    assert!(w.set_config(WellnessConfig::default(), MONDAY + 10 * HOUR, 0));
    assert_eq!(w.ledger.get(DAY).unwrap().screen_ms, HOUR);
    assert!(w.to_persisted().is_some());
    assert_eq!(w.next_deadline(), None);
}

#[test]
fn the_panel_opening_writes_down_screen_time_so_far() {
    let mut w = on();
    settle(&mut w, MONDAY + 9 * HOUR, true);
    assert!(w.panel_opened(MONDAY + 10 * HOUR, 0));
    let t = today(&w, MONDAY + 10 * HOUR);
    assert_eq!(
        (t.screen_ms, t.screen_since_ms),
        (HOUR, Some(MONDAY + 10 * HOUR))
    );
    assert_eq!(t.longest_stretch_ms, HOUR);
    let md = w.diary(MONDAY + 11 * HOUR, 0).unwrap();
    assert!(md.contains("2.0 h at the screen"), "{md}");
}
