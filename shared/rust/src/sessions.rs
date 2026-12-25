#[derive(uniffi::Record)]
pub struct BeadState {
    pub phrase: String,
    pub count: i32,
    pub target: i32,
    pub complete: bool,
}

#[uniffi::export]
pub fn bead_state(total: i32) -> BeadState {
    let total = total.clamp(0, 100);
    let (phrase, start, target) = match total {
        0..=33 => ("الله أكبر", 0, 34),
        34..=66 => ("الحمد لله", 34, 33),
        _ => ("سبحان الله", 67, 33),
    };
    BeadState {
        phrase: phrase.into(),
        count: total - start,
        target,
        complete: total == 100,
    }
}

#[derive(uniffi::Record)]
pub struct PrayerWindow {
    pub start: String,
    pub end: String,
    pub evening: bool,
}

#[uniffi::export]
pub fn prayer_window(prayer: String) -> PrayerWindow {
    let (start, end) = match prayer.as_str() {
        "fajr" => ("fajr", "sunrise"),
        "dhuhr" | "asr" => ("dhuhr", "sunset"),
        "maghrib" | "isha" => ("maghrib", "midnight"),
        other => (other, "midnight"),
    };
    PrayerWindow {
        start: start.into(),
        end: end.into(),
        evening: start == "maghrib",
    }
}

#[derive(uniffi::Record, Default)]
pub struct DetectorState {
    pub count: i32,
    pub baseline: Option<f64>,
    pub covered: bool,
    pub transition: Option<f64>,
    pub last: Option<f64>,
    pub samples: Vec<LightSample>,
}
#[derive(uniffi::Record)]
pub struct LightSample {
    pub time: f64,
    pub light: f64,
}

/// Preserve the two existing camera calibration profiles. Detection uses the same hysteresis.
#[uniffi::export]
pub fn sample_light(
    mut state: DetectorState,
    light: f64,
    time: f64,
    fast_calibration: bool,
) -> DetectorState {
    if !(0.0..=1.0).contains(&light) || !time.is_finite() {
        return state;
    }
    if let Some(last) = state.last {
        if time <= last {
            return state;
        }
        if time - last > 0.3 {
            state.transition = None;
            state.samples.clear();
        }
    }
    state.last = Some(time);
    let Some(baseline) = state.baseline else {
        let (window, min_span, min_samples, max_spread) = if fast_calibration {
            (0.7, 0.5, 5, 0.25)
        } else {
            (1.2, 1., 8, 0.15)
        };
        state.samples.push(LightSample { time, light });
        state.samples.retain(|s| time - s.time <= window);
        if state.samples.len() >= min_samples && time - state.samples[0].time >= min_span {
            let mean =
                state.samples.iter().map(|s| s.light).sum::<f64>() / state.samples.len() as f64;
            let (low, high) = state.samples.iter().fold((1_f64, 0_f64), |(lo, hi), s| {
                (lo.min(s.light), hi.max(s.light))
            });
            if mean >= 0.08 && high - low <= mean * max_spread {
                state.baseline = Some(mean);
                state.samples.clear()
            }
        }
        return state;
    };
    let changing = if state.covered {
        light >= baseline * 0.7
    } else {
        light <= baseline * 0.4
    };
    if changing {
        let since = state.transition.get_or_insert(time);
        if time - *since >= 0.5 {
            state.covered = !state.covered;
            if state.covered {
                state.count += 1
            }
            state.transition = None;
        }
    } else {
        state.transition = None;
        if !state.covered && light >= baseline * 0.7 {
            let rate = if fast_calibration && light > baseline {
                0.05
            } else {
                0.005
            };
            state.baseline = Some(baseline + (light - baseline) * rate);
        }
    }
    state
}

#[test]
fn sample_trace() {
    for fast in [true, false] {
        let mut state = DetectorState::default();
        for i in 0..=30 {
            state = sample_light(state, if i < 15 { 0.8 } else { 0.1 }, i as f64 / 10., fast)
        }
        assert_eq!(state.count, 1);
    }
}
