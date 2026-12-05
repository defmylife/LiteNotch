import Foundation

// Mirrors of `crates/core/src/wellness`. The views draw only what is here;
// every rule (what counts, when a bookend is due, the prompt, the
// suggestions) is the core's.

/// `settings.wellness`; absent from the core's JSON while untouched.
public struct WellnessConfig: Codable, Equatable {
    public var enabled: Bool
    public var morning: Bool
    public var evening: Bool
    public var analytics: Bool

    public static let `default` = WellnessConfig(enabled: false, morning: true, evening: true, analytics: true)
}

extension Settings {
    /// `wellness` with the core's defaults filled in; setting it back to the
    /// defaults leaves the key out again, as the core does.
    public var wellnessConfig: WellnessConfig {
        get { wellness ?? .default }
        set { wellness = newValue == .default ? nil : newValue }
    }
}

public enum WellnessSlot: String, Codable, CaseIterable {
    case am, pm
}

public enum Bookend: String, Codable, CaseIterable {
    case morning, day, evening, unknown
    public init(from decoder: Decoder) throws {
        self = Bookend(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

public enum WellnessTheme: String, Codable, CaseIterable {
    case control, premeditatio, gratitude, people, unknown
    case eveningReview = "evening_review"
    case mementoMori = "memento_mori"
    case amorFati = "amor_fati"
    case viewFromAbove = "view_from_above"
    public init(from decoder: Decoder) throws {
        self = WellnessTheme(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

public enum InsightKind: String, Codable, CaseIterable {
    case suggestion, noticed, unknown
    public init(from decoder: Decoder) throws {
        self = InsightKind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

public struct WellnessPrompt: Codable, Equatable {
    public var theme: WellnessTheme
    public var label: String
    public var text: String
}

public struct WellnessReview: Codable, Equatable {
    public var question: Int
    public var text: String
}

public struct WellnessDecisions: Codable, Equatable {
    public var allow: Int
    public var deny: Int
    public var pass: Int
    public var answers: Int
    public var plans: Int
}

public struct WellnessToday: Codable, Equatable {
    public var dayMs: Int
    public var bookend: Bookend
    public var prompt: WellnessPrompt?
    public var intention: String?
    public var moodAm: Int?
    public var moodPm: Int?
    public var review: WellnessReview?
    public var questions: [String]
    /// Counted up to `screenSinceMs`; while that is set, the time since adds on.
    public var screenMs: Int
    public var screenSinceMs: Int?
    public var longestStretchMs: Int
    public var breaks: Int
    public var waterRefills: Int
    public var stretchRefills: Int
    public var decisions: WellnessDecisions
    public var decisionsTotal: Int
    public var appSwitches: Int
    public var waterings: Int
    public var plantStage: Int
}

public struct WellnessWeekDay: Codable, Equatable {
    public var dayMs: Int
    public var plantStage: Int
    public var mood: Int?
    public var decisions: Int
    public var screenMs: Int
}

public struct WellnessSeries: Codable, Equatable {
    public var metric: String
    public var label: String
    public var unit: String
    public var values: [Int]
    public var average: Double
}

public struct WellnessInsight: Codable, Equatable {
    public var id: String
    public var kind: InsightKind
    public var text: String
    public var why: String
    public var source: String
}

public struct WellnessView: Codable, Equatable {
    public var today: WellnessToday
    public var week: [WellnessWeekDay]
    public var series: [WellnessSeries]
    public var insights: [WellnessInsight]
}

/// Text for the wellness views; pure, so it can be unit tested.
public enum WellnessText {
    /// Short names for the evening's three questions, as chips.
    public static let questionChips = ["Did well", "Fell short", "Tomorrow"]
    public static let moods = ["Rough", "Low", "Okay", "Good", "Great"]

    /// Screen time up to `nowMs`: the counted part plus the time since.
    public static func screenMs(_ t: WellnessToday, nowMs: Int) -> Int {
        t.screenMs + max(0, nowMs - (t.screenSinceMs ?? nowMs))
    }

    /// `4.5 h`, `40 min`.
    public static func duration(_ ms: Int) -> String {
        let mins = (ms + 30_000) / 60_000
        if mins < 60 { return "\(mins) min" }
        let tenths = (ms + 180_000) / 360_000
        return "\(tenths / 10).\(tenths % 10) h"
    }

    /// "Today, plainly": facts only, no judging.
    public static func facts(_ t: WellnessToday, nowMs: Int) -> [String] {
        [
            "\(duration(screenMs(t, nowMs: nowMs))) at the screen",
            "longest stretch \(duration(t.longestStretchMs))",
            plural(t.breaks, "break"),
            plural(t.waterRefills + t.stretchRefills, "refill"),
            plural(t.decisionsTotal, "decision") + " in the notch",
            plural(t.appSwitches, "app switch", "app switches"),
        ]
    }

    public static func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        "\(n) \(n == 1 ? one : (many ?? one + "s"))"
    }

    /// A metric's value with its unit: `52 min`, `3`, `4/5`.
    public static func value(_ v: Double, unit: String) -> String {
        let n = v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v)
        switch unit {
        case "min": return duration(Int(v * 60_000))
        case "": return n
        default: return n + unit
        }
    }

    /// One letter for the weekday of `dayMs` (the day's 03:00).
    public static func weekday(_ dayMs: Int, calendar: Calendar = .current) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(dayMs) / 1000)
        let i = calendar.component(.weekday, from: date) - 1
        return String(calendar.veryShortWeekdaySymbols[i])
    }

    /// "Mon", the weekday of `dayMs` (the day's 03:00), short.
    public static func weekdayShort(_ dayMs: Int, calendar: Calendar = .current) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(dayMs) / 1000)
        let i = calendar.component(.weekday, from: date) - 1
        return String(calendar.shortWeekdaySymbols[i])
    }

    /// The first suggestion and the first thing noticed, for the week card.
    public static func tryThis(_ w: WellnessView) -> WellnessInsight? {
        w.insights.first { $0.kind == .suggestion }
    }

    public static func noticed(_ w: WellnessView) -> WellnessInsight? {
        w.insights.first { $0.kind == .noticed }
    }
}
