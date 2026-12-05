//! Today's plant: it grows with each watering (a completed break, a water
//! or stretch refill, a saved reflection). It never withers and nothing
//! carries over from yesterday: no streaks.

/// The highest stage, a plant in flower.
pub const MAX_STAGE: u8 = 4;

/// Stage for `waterings`: 0 a seed, 1 a sprout (1), 2 leaves (2–3),
/// 3 a young plant (4–5), 4 in flower (6 or more).
pub fn stage(waterings: u32) -> u8 {
    match waterings {
        0 => 0,
        1 => 1,
        2..=3 => 2,
        4..=5 => 3,
        _ => MAX_STAGE,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stages() {
        let got: Vec<u8> = (0..9).map(stage).collect();
        assert_eq!(got, [0, 1, 2, 2, 3, 3, 4, 4, 4]);
        assert_eq!(stage(u32::MAX), MAX_STAGE);
    }
}
