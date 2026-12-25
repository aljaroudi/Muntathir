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

#[derive(uniffi::Record, Default, Clone, Copy)]
pub struct LightReading {
    pub count: i32,
    pub baseline: Option<f64>,
}

#[derive(Default)]
struct DetectorState {
    reading: LightReading,
    covered: bool,
    transition: Option<f64>,
    last: Option<f64>,
    samples: Vec<LightSample>,
}
struct LightSample {
    time: f64,
    light: f64,
}

#[derive(uniffi::Object)]
pub struct LightDetector {
    state: std::sync::Mutex<DetectorState>,
    fast_calibration: bool,
}

#[uniffi::export]
impl LightDetector {
    #[uniffi::constructor]
    pub fn new(fast_calibration: bool) -> Self {
        Self {
            state: Default::default(),
            fast_calibration,
        }
    }
    pub fn sample(&self, light: f64, time: f64) -> LightReading {
        let mut state = self.state.lock().unwrap();
        sample_light(&mut state, light, time, self.fast_calibration);
        state.reading
    }
}

fn sample_light(state: &mut DetectorState, light: f64, time: f64, fast_calibration: bool) {
    if !(0.0..=1.0).contains(&light) || !time.is_finite() {
        return;
    }
    if let Some(last) = state.last {
        if time <= last {
            return;
        }
        if time - last > 0.3 {
            state.transition = None;
            state.samples.clear();
        }
    }
    state.last = Some(time);
    let Some(baseline) = state.reading.baseline else {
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
                state.reading.baseline = Some(mean);
                state.samples.clear()
            }
        }
        return;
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
                state.reading.count += 1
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
            state.reading.baseline = Some(baseline + (light - baseline) * rate);
        }
    }
}

#[test]
fn sample_trace() {
    for fast in [true, false] {
        let detector = LightDetector::new(fast);
        for i in 0..=30 {
            detector.sample(if i < 15 { 0.8 } else { 0.1 }, i as f64 / 10.);
        }
        assert_eq!(detector.sample(0.1, 3.1).count, 1);
    }
}
