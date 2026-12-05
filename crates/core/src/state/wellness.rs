//! Where the core's events reach `wellness` (spec: one-line calls in
//! `state.rs`; the few that need more than a line live here).

use crate::wellness::DecisionKind;

use super::{export_path_ok, Command, Core, Decision, Effect, ExportKind};

impl Core {
    /// What the user's choice on a pending request counts as (D3): a plan's
    /// Allow or Deny is a plan decision.
    pub(super) fn decision_kind(&self, request_id: &str, decision: Decision) -> DecisionKind {
        let plan = self
            .agents
            .pending()
            .iter()
            .any(|r| r.id == request_id && r.tool_name == "ExitPlanMode");
        match decision {
            Decision::Allow | Decision::Deny if plan => DecisionKind::Plan,
            Decision::Allow => DecisionKind::Allow,
            Decision::Deny => DecisionKind::Deny,
            Decision::Pass => DecisionKind::Pass,
        }
    }

    pub(super) fn wellness_answered(&mut self, now: u64) {
        self.dirty |= self
            .wellness
            .decision(DecisionKind::Answer, now, self.utc_offset_secs);
    }

    /// The front app changed: counted, never named (D4).
    pub(super) fn wellness_front_app(&mut self, before: Option<String>, now: u64) {
        if self.front_app.is_some() && self.front_app != before {
            self.dirty |= self.wellness.app_switch(now, self.utc_offset_secs);
        }
    }

    pub(super) fn settle_wellness(&mut self, now: u64) {
        let counting = !self.is_away();
        self.dirty |= self
            .wellness
            .settle(now, self.utc_offset_secs, counting, &self.settings.day);
    }

    pub(super) fn wellness_command(&mut self, cmd: Command, now: u64, fx: &mut Vec<Effect>) {
        let off = self.utc_offset_secs;
        let w = &mut self.wellness;
        self.dirty |= match cmd {
            Command::WellnessMood { slot, value } => w.mood(slot, value, now, off),
            Command::WellnessIntention { text } => w.intention(&text, now, off),
            Command::WellnessReview { question, text } => w.review(question, &text, now, off),
            Command::WellnessPromptNext => w.prompt_next(now, off),
            Command::WellnessSkip { slot } => w.skip(slot, now, off),
            Command::WellnessCopyDiary => {
                if let Some(md) = w.diary(now, off) {
                    fx.push(Effect::WriteClipboard(md));
                }
                false
            }
            Command::WellnessClear => w.clear(now),
            Command::ExportCsv {
                kind,
                path,
                include_text,
            } => {
                if export_path_ok(&path) {
                    let contents = match kind {
                        ExportKind::Wellness => w.csv(include_text),
                        ExportKind::Analytics => self.analytics.csv(),
                    };
                    fx.push(Effect::WriteFile { path, contents });
                }
                false
            }
            _ => false,
        };
    }
}

#[cfg(test)]
mod tests {
    use super::super::*;
    use crate::agent::HookOutcome;
    use crate::wellness::{Bookend, WellnessConfig};
    use serde_json::json;

    // Monday 2026-11-16 09:00 UTC.
    const T0: u64 = 1_794_787_200_000 + 9 * 3_600_000;

    fn on() -> Core {
        let mut c = Core::default();
        let mut s = c.settings().clone();
        s.wellness = WellnessConfig {
            enabled: true,
            ..WellnessConfig::default()
        };
        c.apply(
            Input::Command(Command::SetSettings {
                settings: Box::new(s),
            }),
            T0,
        );
        c
    }

    fn cmd(c: &mut Core, command: Command, now: u64) -> Vec<Effect> {
        c.apply(Input::Command(command), now)
    }

    fn request(c: &mut Core, tool: &str, input: serde_json::Value, now: u64) -> String {
        let (outcome, _) = c.hook(
            &json!({"hook_event_name":"PermissionRequest","session_id":"s1","cwd":"/work/api",
                    "tool_name":tool,"tool_input":input})
            .to_string(),
            now,
        );
        match outcome {
            HookOutcome::Pending(id) => id,
            other => panic!("expected a pending request, got {other:?}"),
        }
    }

    fn decisions(c: &Core, now: u64) -> crate::wellness::Decisions {
        c.view(now).wellness.unwrap().today.decisions
    }

    #[test]
    fn off_the_view_model_and_the_saved_file_are_as_before() {
        let mut c = Core::default();
        let id = request(&mut c, "Bash", json!({"command":"ls"}), T0);
        cmd(
            &mut c,
            Command::AgentDecide {
                request_id: id,
                decision: Decision::Allow,
            },
            T0 + 1,
        );
        cmd(
            &mut c,
            Command::FrontApp {
                bundle_id: Some("com.apple.Terminal".into()),
            },
            T0 + 2,
        );
        cmd(
            &mut c,
            Command::WellnessMood {
                slot: Slot::Am,
                value: 3,
            },
            T0 + 3,
        );
        cmd(&mut c, Command::PanelOpened, T0 + 4);
        assert!(cmd(&mut c, Command::WellnessCopyDiary, T0 + 5).is_empty());
        let view = serde_json::to_value(c.view(T0 + 5)).unwrap();
        assert!(view.get("wellness").is_none());
        assert!(view["settings"].get("wellness").is_none());
        let saved = serde_json::to_value(c.persisted()).unwrap();
        assert!(saved.get("wellness").is_none());
        assert!(saved["settings"].get("wellness").is_none());
        // A file written before wellness existed loads and writes back alike.
        let back: Persisted = serde_json::from_value(saved.clone()).unwrap();
        assert_eq!(
            serde_json::to_value(Core::new(back).persisted()).unwrap(),
            saved
        );
    }

    #[test]
    fn user_decisions_are_counted_and_an_expired_request_is_not() {
        let mut c = on();
        let a = request(&mut c, "Bash", json!({"command":"ls"}), T0);
        cmd(
            &mut c,
            Command::AgentDecide {
                request_id: a,
                decision: Decision::Allow,
            },
            T0 + 1,
        );
        let b = request(&mut c, "Bash", json!({"command":"rm x"}), T0 + 2);
        cmd(
            &mut c,
            Command::AgentDecide {
                request_id: b,
                decision: Decision::Deny,
            },
            T0 + 3,
        );
        let p = request(&mut c, "Bash", json!({"command":"make"}), T0 + 4);
        cmd(
            &mut c,
            Command::AgentDecide {
                request_id: p,
                decision: Decision::Pass,
            },
            T0 + 5,
        );
        let plan = request(&mut c, "ExitPlanMode", json!({"plan":"Do it"}), T0 + 6);
        cmd(
            &mut c,
            Command::AgentDecide {
                request_id: plan,
                decision: Decision::Allow,
            },
            T0 + 7,
        );
        let q = request(
            &mut c,
            "AskUserQuestion",
            json!({"questions":[{"question":"Which DB?","header":"Database","multiSelect":false,
                "options":[{"label":"Postgres","description":""},{"label":"SQLite","description":""}]}]}),
            T0 + 8,
        );
        cmd(
            &mut c,
            Command::AgentAnswer {
                request_id: q,
                answers: vec![vec!["SQLite".into()]],
            },
            T0 + 9,
        );
        // Left to expire: an automatic Pass, not the user's.
        request(&mut c, "Bash", json!({"command":"ls -la"}), T0 + 10);
        let late = T0 + 10 + 120_000;
        c.apply(Input::Tick, late);
        let d = decisions(&c, late);
        assert_eq!(
            (d.allow, d.deny, d.pass, d.plans, d.answers),
            (1, 1, 1, 1, 1)
        );
        assert!(c.view(late).agents.pending.is_empty(), "it did expire");
    }

    #[test]
    fn breaks_refills_and_app_switches_water_the_plant() {
        let mut c = on();
        let mut s = c.settings().clone();
        s.body.water_mins = 90;
        s.body.stretch_mins = 60;
        s.pomodoro.focus_secs = 60;
        s.pomodoro.short_break_secs = 60;
        cmd(
            &mut c,
            Command::SetSettings {
                settings: Box::new(s),
            },
            T0,
        );
        cmd(&mut c, Command::BodyDrink, T0 + 1);
        cmd(&mut c, Command::BodyStretch, T0 + 2);
        cmd(&mut c, Command::PomodoroToggle, T0 + 3);
        c.apply(Input::Tick, T0 + 3 + 60_000);
        // The break must start by hand or by itself; run it to its end.
        let mut t = T0 + 3 + 60_000;
        while c.view(t).wellness.unwrap().today.breaks == 0 && t < T0 + 600_000 {
            if c.view(t).pomodoro.run_state != RunState::Running {
                cmd(&mut c, Command::PomodoroToggle, t);
            }
            t = c.next_deadline().unwrap_or(t + 1_000).max(t + 1);
            c.apply(Input::Tick, t);
        }
        for app in [
            "com.apple.Terminal",
            "com.apple.Terminal",
            "com.apple.Safari",
        ] {
            cmd(
                &mut c,
                Command::FrontApp {
                    bundle_id: Some(app.into()),
                },
                t,
            );
        }
        let today = c.view(t).wellness.unwrap().today;
        assert_eq!(
            (
                today.water_refills,
                today.stretch_refills,
                today.breaks,
                today.app_switches
            ),
            (1, 1, 1, 2)
        );
        assert_eq!(today.plant_stage, 2, "three waterings");
        let saved = serde_json::to_string(&c.persisted()).unwrap();
        assert!(!saved.contains("Terminal"), "no app names on disk");
    }

    #[test]
    fn check_in_review_and_the_diary() {
        let mut c = on();
        assert_eq!(c.view(T0).wellness.unwrap().today.bookend, Bookend::Morning);
        assert!(c.view(T0).wellness.unwrap().today.prompt.is_some());
        cmd(
            &mut c,
            Command::WellnessMood {
                slot: Slot::Am,
                value: 4,
            },
            T0,
        );
        cmd(
            &mut c,
            Command::WellnessIntention {
                text: "Walk at lunch".into(),
            },
            T0,
        );
        assert!(c.take_dirty());
        let before = c.view(T0).wellness.unwrap().today.prompt;
        cmd(&mut c, Command::WellnessPromptNext, T0);
        assert_ne!(c.view(T0).wellness.unwrap().today.prompt, before);
        assert_eq!(c.view(T0).wellness.unwrap().today.bookend, Bookend::Day);
        let evening = T0 + 10 * 3_600_000;
        c.apply(Input::Tick, evening);
        assert_eq!(
            c.view(evening).wellness.unwrap().today.bookend,
            Bookend::Evening
        );
        cmd(
            &mut c,
            Command::WellnessReview {
                question: 2,
                text: "The sun".into(),
            },
            evening,
        );
        cmd(&mut c, Command::WellnessSkip { slot: Slot::Pm }, evening);
        assert_eq!(
            c.view(evening).wellness.unwrap().today.bookend,
            Bookend::Day
        );
        let fx = cmd(&mut c, Command::WellnessCopyDiary, evening);
        let [Effect::WriteClipboard(md)] = fx.as_slice() else {
            panic!("{fx:?}")
        };
        assert!(md.contains("Intention: Walk at lunch"));
        assert!(md.contains("*What will I do differently tomorrow?*\nThe sun"));
        // Saved and restored.
        let back = Core::new(c.persisted());
        assert_eq!(back.view(evening).wellness.unwrap().today.mood_am, Some(4));
    }

    #[test]
    fn wakes_only_at_the_bookends_and_three_am() {
        let mut c = on();
        assert_eq!(c.next_deadline(), Some(T0 + 5 * 3_600_000), "14:00");
        let v = c.view(T0);
        // Away and back changes the view; time alone does not.
        c.apply(Input::Tick, T0 + 3_600_000);
        assert_eq!(c.view(T0 + 3_600_000), v);
        cmd(&mut c, Command::ScreenAway { away: true }, T0 + 3_600_000);
        assert_eq!(
            c.view(T0 + 3_600_000).wellness.unwrap().today.screen_ms,
            3_600_000
        );
    }

    #[test]
    fn the_commands_have_the_wire_format_the_shell_sends() {
        for (json, want) in [
            (
                json!({"cmd":"wellness_mood","slot":"am","value":3}),
                Command::WellnessMood {
                    slot: Slot::Am,
                    value: 3,
                },
            ),
            (
                json!({"cmd":"wellness_intention","text":"x"}),
                Command::WellnessIntention { text: "x".into() },
            ),
            (
                json!({"cmd":"wellness_review","question":1,"text":"y"}),
                Command::WellnessReview {
                    question: 1,
                    text: "y".into(),
                },
            ),
            (
                json!({"cmd":"wellness_prompt_next"}),
                Command::WellnessPromptNext,
            ),
            (
                json!({"cmd":"wellness_skip","slot":"pm"}),
                Command::WellnessSkip { slot: Slot::Pm },
            ),
            (
                json!({"cmd":"wellness_copy_diary"}),
                Command::WellnessCopyDiary,
            ),
        ] {
            assert_eq!(serde_json::from_value::<Command>(json).unwrap(), want);
        }
    }

    #[test]
    fn export_writes_only_a_csv_path_and_text_only_when_asked() {
        let mut c = on();
        cmd(
            &mut c,
            Command::WellnessIntention {
                text: "calm".into(),
            },
            T0,
        );
        let export = |c: &mut Core, path: &str, include_text: bool| {
            cmd(
                c,
                Command::ExportCsv {
                    kind: ExportKind::Wellness,
                    path: path.into(),
                    include_text,
                },
                T0,
            )
        };
        match export(&mut c, "/Users/me/Wellness.CSV", false).as_slice() {
            [Effect::WriteFile { path, contents }] => {
                assert_eq!(path, "/Users/me/Wellness.CSV");
                assert!(contents.starts_with("date,screen_minutes"));
                assert!(!contents.contains("calm"));
            }
            other => panic!("expected one write, got {other:?}"),
        }
        match export(&mut c, "/tmp/w.csv", true).as_slice() {
            [Effect::WriteFile { contents, .. }] => assert!(contents.contains(",calm,")),
            other => panic!("expected one write, got {other:?}"),
        }
        for bad in [
            "w.csv",
            "/tmp/w.txt",
            "/tmp/../etc/w.csv",
            "/tmp/a\0.csv",
            "",
        ] {
            assert!(export(&mut c, bad, false).is_empty(), "{bad:?} is refused");
        }
        assert!(!export_path_ok(&format!("/{}.csv", "a".repeat(1100))));
        match cmd(
            &mut c,
            Command::ExportCsv {
                kind: ExportKind::Analytics,
                path: "/tmp/a.csv".into(),
                include_text: true,
            },
            T0,
        )
        .as_slice()
        {
            [Effect::WriteFile { contents, .. }] => {
                assert!(contents.starts_with("date,feature,count\r\n"))
            }
            other => panic!("expected one write, got {other:?}"),
        }
    }

    #[test]
    fn turning_wellness_off_keeps_the_history_and_only_delete_clears_it() {
        let mut c = on();
        cmd(
            &mut c,
            Command::WellnessIntention {
                text: "calm".into(),
            },
            T0,
        );
        assert_eq!(c.view(T0).wellness_kept, 1);
        let mut s = c.settings().clone();
        s.wellness.enabled = false;
        cmd(
            &mut c,
            Command::SetSettings {
                settings: Box::new(s),
            },
            T0 + 1000,
        );
        let v = c.view(T0 + 1000);
        assert!(v.wellness.is_none());
        assert_eq!(v.wellness_kept, 1, "off is not delete (D10)");
        assert!(c.persisted().wellness.is_some());
        c.take_dirty();
        cmd(&mut c, Command::WellnessClear, T0 + 2000);
        assert!(c.take_dirty());
        assert_eq!(c.view(T0 + 2000).wellness_kept, 0);
        assert!(c.persisted().wellness.is_none(), "nothing left to write");
        let json = serde_json::to_value(c.view(T0 + 2000)).unwrap();
        assert!(json.get("wellness_kept").is_none(), "left out at 0");
    }
}
