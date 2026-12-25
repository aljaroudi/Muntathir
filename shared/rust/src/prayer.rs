/*
 *
 * Copyright © 2018 Batoul Apps. All rights reserved.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 */
// Adapted from the repository's Kotlin port of Adhan Swift 1.5.0.
// Angles are in degrees except where explicitly converted for trigonometry.
fn wrap(x: f64) -> f64 {
    x.rem_euclid(360.)
}

struct Sun {
    dec: f64,
    ra: f64,
    sidereal: f64,
}
impl Sun {
    fn at(day: i32) -> Self {
        let t = (f64::from(day) + 2440587.5 - 2451545.) / 36525.;
        let l = wrap(280.4664567 + 36000.76983 * t + 0.0003032 * t * t);
        let moon = wrap(218.3165 + 481267.8813 * t).to_radians();
        let node = wrap(125.04452 - 1934.136261 * t + 0.0020708 * t * t + t.powi(3) / 450000.)
            .to_radians();
        let m = wrap(357.52911 + 35999.05029 * t - 0.0001537 * t * t).to_radians();
        let center = (1.914602 - 0.004817 * t - 0.000014 * t * t) * m.sin()
            + (0.019993 - 0.000101 * t) * (2. * m).sin()
            + 0.000289 * (3. * m).sin();
        let omega = (125.04 - 1934.136 * t).to_radians();
        let lambda = wrap(l + center - 0.00569 - 0.00478 * omega.sin()).to_radians();
        let epsilon = 23.439291 - 0.013004167 * t - 0.0000001639 * t * t + 0.0000005036 * t.powi(3);
        let apparent = (epsilon + 0.00256 * omega.cos()).to_radians();
        let theta = wrap(
            280.46061837 + 360.98564736629 * (t * 36525.) + 0.000387933 * t * t
                - t.powi(3) / 38710000.,
        );
        let sun = l.to_radians();
        let psi = (-17.2 * node.sin() - 1.32 * (2. * sun).sin() - 0.23 * (2. * moon).sin()
            + 0.21 * (2. * node).sin())
            / 3600.;
        let correction = (9.2 * node.cos() + 0.57 * (2. * sun).cos() + 0.10 * (2. * moon).cos()
            - 0.09 * (2. * node).cos())
            / 3600.;
        Self {
            dec: (apparent.sin() * lambda.sin()).asin().to_degrees(),
            ra: wrap(
                (apparent.cos() * lambda.sin())
                    .atan2(lambda.cos())
                    .to_degrees(),
            ),
            sidereal: theta + psi * (epsilon + correction).to_radians().cos(),
        }
    }
}

struct SolarDay {
    day: i32,
    lat: f64,
    lon: f64,
    previous: Sun,
    sun: Sun,
    next: Sun,
    transit: f64,
}
impl SolarDay {
    fn new(day: i32, lat: f64, lon: f64) -> Self {
        let sun = Sun::at(day);
        let mut transit = ((sun.ra - lon - sun.sidereal) / 360.).rem_euclid(1.);
        let expected = ((12. - lon / 15.) / 24.).rem_euclid(1.);
        if transit - expected > 0.5 {
            transit -= 1.
        } else if expected - transit > 0.5 {
            transit += 1.
        }
        Self {
            day,
            lat: lat.to_radians(),
            lon,
            previous: Sun::at(day - 1),
            sun,
            next: Sun::at(day + 1),
            transit,
        }
    }
    fn hour_angle(&self, m: f64) -> f64 {
        let a = wrap(self.sun.ra - self.previous.ra);
        let b = wrap(self.next.ra - self.sun.ra);
        let ra = wrap(self.sun.ra + m / 2. * (a + b + m * (b - a)));
        wrap(self.sun.sidereal + 360.985647 * m) + self.lon - ra
    }
    fn seconds(&self, m: f64) -> Option<f64> {
        let value = m * 24.;
        if !value.is_normal() {
            return None;
        }
        let hours = value.floor();
        let minutes = ((value - hours) * 60.).floor();
        let seconds = ((value - (hours + minutes / 60.)) * 3600.).floor();
        Some(f64::from(self.day) * 86400. + hours * 3600. + minutes * 60. + seconds)
    }
    fn noon(&self) -> Option<f64> {
        let h = self.hour_angle(self.transit);
        self.seconds(self.transit - (h - 360. * (h / 360.).round()) / 360.)
    }
    fn crossing(&self, altitude: f64, evening: bool) -> Option<f64> {
        let dec = self.sun.dec.to_radians();
        let lat = self.lat;
        let angle = ((altitude.to_radians().sin() - lat.sin() * dec.sin())
            / (lat.cos() * dec.cos()))
        .acos()
        .to_degrees();
        let m = self.transit + if evening { angle / 360. } else { -angle / 360. };
        let a = self.sun.dec - self.previous.dec;
        let b = self.next.dec - self.sun.dec;
        let d = (self.sun.dec + m / 2. * (a + b + m * (b - a))).to_radians();
        let h = self.hour_angle(m).to_radians();
        let actual = (lat.sin() * d.sin() + lat.cos() * d.cos() * h.cos())
            .asin()
            .to_degrees();
        self.seconds(m + (actual - altitude) / (360. * d.cos() * lat.cos() * h.sin()))
    }
    fn asr(&self) -> Option<f64> {
        let tangent = (self.lat - self.sun.dec.to_radians()).abs().tan();
        self.crossing((1. / (1. + tangent)).atan().to_degrees(), true)
    }
    fn daylight(&self) -> Option<(f64, f64)> {
        Some((
            self.crossing(-50. / 60., false)?,
            self.crossing(-50. / 60., true)?,
        ))
    }
    fn dawn(&self, angle: f64, rise: f64, portion: f64) -> f64 {
        self.crossing(-angle, false)
            .unwrap_or(rise - portion)
            .max(rise - portion)
    }
}
fn minute(t: f64) -> f64 {
    ((t + 30.) / 60.).floor() * 60.
}

#[cfg_attr(not(target_arch = "wasm32"), derive(uniffi::Enum))]
pub enum CalculationMethod {
    Tehran,
    Jafari,
    UmmAlQura,
}

/// UTC seconds. Midnight can be unavailable even when today's prayers are known.
#[cfg_attr(not(target_arch = "wasm32"), derive(uniffi::Record))]
pub struct Schedule {
    pub imsak: f64,
    pub fajr: f64,
    pub sunrise: f64,
    pub dhuhr: f64,
    pub asr: f64,
    pub sunset: f64,
    pub maghrib: f64,
    pub isha: f64,
    pub midnight: Option<f64>,
}

#[cfg(target_arch = "wasm32")]
#[wasm_bindgen::prelude::wasm_bindgen(js_name = prayer_times)]
pub fn web_times(day: i32, lat: f64, lon: f64, method: &str, imsak: i32) -> Vec<f64> {
    let method = match method {
        "tehran" => CalculationMethod::Tehran,
        "jafari" => CalculationMethod::Jafari,
        "ummAlQura" => CalculationMethod::UmmAlQura,
        _ => return vec![],
    };
    let Some(s) = prayer_times(day, lat, lon, method, imsak) else {
        return vec![];
    };
    let mut times = vec![
        s.imsak, s.fajr, s.sunrise, s.dhuhr, s.asr, s.sunset, s.maghrib, s.isha,
    ];
    times.extend(s.midnight);
    times
}

#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn prayer_times(
    day: i32,
    latitude: f64,
    longitude: f64,
    method: CalculationMethod,
    imsak_minutes: i32,
) -> Option<Schedule> {
    let (lat, lon, imsak) = (latitude, longitude, imsak_minutes);
    if !(-90.0..=90.0).contains(&lat)
        || !(-180.0..=180.0).contains(&lon)
        || !(-1000000..=1000000).contains(&day)
    {
        return None;
    }
    let (angle, maghrib_angle) = match method {
        CalculationMethod::Tehran => (17.7, Some(4.5)),
        CalculationMethod::Jafari => (16., Some(4.)),
        CalculationMethod::UmmAlQura => (18.5, None),
    };
    let today = SolarDay::new(day, lat, lon);
    let tomorrow = SolarDay::new(day + 1, lat, lon);
    let (rise, set) = today.daylight()?;
    let (next_rise, next_set) = tomorrow.daylight()?;
    let divisor = if lat > 48. { 7. } else { 2. };
    let portion = (next_rise - set) / divisor;
    let fajr = minute(today.dawn(angle, rise, portion));
    let isha = if maghrib_angle.is_some() {
        today
            .crossing(-14., true)
            .unwrap_or(set + portion)
            .min(set + portion)
    } else if super::baseline_month(day)? % 12 == 8 {
        set + 7200.
    } else {
        set + 5400.
    };
    let maghrib = if let Some(a) = maghrib_angle {
        let candidate = today.crossing(-a, true)?;
        if minute(candidate) <= minute(set) || candidate >= isha {
            return None;
        }
        candidate
    } else {
        set
    };
    let midnight = if let Some((rise2, _)) = SolarDay::new(day + 2, lat, lon).daylight()
        && tomorrow.asr().is_some()
    {
        let next = minute(tomorrow.dawn(angle, next_rise, (rise2 - next_set) / divisor));
        Some(((minute(set) + next) / 120.).round() * 60.)
    } else {
        None
    };
    Some(Schedule {
        imsak: fajr - f64::from(imsak.clamp(0, 120)) * 60.,
        fajr,
        sunrise: minute(rise),
        dhuhr: minute(today.noon()?),
        asr: minute(today.asr()?),
        sunset: minute(set),
        maghrib: minute(maghrib),
        isha: minute(isha),
        midnight,
    })
}
