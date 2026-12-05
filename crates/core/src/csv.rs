//! CSV for the user's own exports (wellness, feature counts): RFC 4180
//! quoting, plus a guard against spreadsheet formulas. Pure; the runtime
//! writes the text to the file the user chose in a save panel.

/// One field: quoted when it holds a comma, a quote or a line break. Text
/// starting with `=`, `+`, `-`, `@` (or a tab or carriage return) gets a
/// leading `'`, so a spreadsheet shows it instead of running it.
pub fn field(value: &str) -> String {
    let guarded = if value.starts_with(['=', '+', '-', '@', '\t', '\r']) {
        format!("'{value}")
    } else {
        value.to_string()
    };
    if guarded.contains([',', '"', '\n', '\r']) {
        format!("\"{}\"", guarded.replace('"', "\"\""))
    } else {
        guarded
    }
}

/// One line, ending in CRLF as RFC 4180 asks.
pub fn row<S: AsRef<str>>(fields: &[S]) -> String {
    let mut line = fields
        .iter()
        .map(|f| field(f.as_ref()))
        .collect::<Vec<_>>()
        .join(",");
    line.push_str("\r\n");
    line
}

/// `YYYY-MM-DD` of day number `day` since 1970-01-01.
pub fn date(day: u32) -> String {
    let (y, m, d) = crate::wellness::diary::civil(day);
    format!("{y:04}-{m:02}-{d:02}")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn plain_fields_stay_as_they_are() {
        assert_eq!(field("abc"), "abc");
        assert_eq!(field(""), "");
        assert_eq!(field("12"), "12");
    }

    #[test]
    fn commas_quotes_and_line_breaks_are_quoted() {
        assert_eq!(field("a,b"), "\"a,b\"");
        assert_eq!(field("say \"hi\""), "\"say \"\"hi\"\"\"");
        assert_eq!(field("two\nlines"), "\"two\nlines\"");
    }

    #[test]
    fn formulas_are_shown_not_run() {
        assert_eq!(field("=1+1"), "'=1+1");
        assert_eq!(field("+1"), "'+1");
        assert_eq!(field("-x"), "'-x");
        assert_eq!(field("@SUM(A1)"), "'@SUM(A1)");
        assert_eq!(
            field("=HYPERLINK(\"x\",\"y\")"),
            "\"'=HYPERLINK(\"\"x\"\",\"\"y\"\")\""
        );
    }

    #[test]
    fn rows_end_in_crlf_and_dates_are_iso() {
        assert_eq!(row(&["a", "b,c"]), "a,\"b,c\"\r\n");
        assert_eq!(date(0), "1970-01-01");
        assert_eq!(date(20_773), "2026-11-16");
    }
}
