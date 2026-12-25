#[cfg(not(target_arch = "wasm32"))]
mod lexicon;

#[cfg(not(target_arch = "wasm32"))]
mod relevance;

#[cfg(not(target_arch = "wasm32"))]
mod sessions;

#[cfg(not(target_arch = "wasm32"))]
mod sky;

#[cfg(not(target_arch = "wasm32"))]
mod quran;

mod text;
pub use text::search_key;
mod calendar;
mod prayer;

#[cfg(not(target_arch = "wasm32"))]
uniffi::setup_scaffolding!();

const STARTS: &[i32] = include!(concat!(env!("OUT_DIR"), "/months.rs"));
const FIRST: i32 = 1349 * 12 + 11;

#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn baseline_start(month_index: i32) -> Option<i32> {
    STARTS
        .get(month_index.checked_sub(FIRST)? as usize)
        .copied()
}

#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn baseline_month(epoch_day: i32) -> Option<i32> {
    let end = STARTS.partition_point(|start| *start <= epoch_day);
    if end == 0 || end == STARTS.len() {
        None
    } else {
        Some(FIRST + end as i32 - 1)
    }
}

/// Initial great-circle bearing clockwise from true north, matching the Adhan Kaaba coordinates.
#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn qibla(latitude: f64, longitude: f64) -> Option<f64> {
    if !(-90.0..=90.0).contains(&latitude) || !(-180.0..=180.0).contains(&longitude) {
        return None;
    }
    let lat = latitude.to_radians();
    let delta = (39.8261818 - longitude).to_radians();
    let x = lat.cos() * 21.4225241_f64.to_radians().tan() - lat.sin() * delta.cos();
    Some((delta.sin().atan2(x).to_degrees() + 360.0) % 360.0)
}

#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn heading_error(bearing: f64, heading: f64) -> Option<f64> {
    if !(0.0..360.0).contains(&bearing) || !(0.0..360.0).contains(&heading) {
        return None;
    }
    Some((bearing - heading + 540.0) % 360.0 - 180.0)
}

#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn reading_minutes(words: u32) -> u32 {
    words.div_ceil(200)
}

#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn verse_index(month: u32, day: u32) -> Option<u32> {
    if !(1..=12).contains(&month) || !(1..=30).contains(&day) {
        return None;
    }
    Some((month - 1) * 30 + day - 1)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn month_boundaries() {
        assert_eq!(baseline_month(-14138), None);
        for (i, pair) in STARTS.windows(2).enumerate() {
            let index = FIRST + i as i32;
            assert_eq!(baseline_start(index), Some(pair[0]));
            for day in pair[0]..pair[1] {
                assert_eq!(baseline_month(day), Some(index))
            }
        }
        assert_eq!(baseline_month(*STARTS.last().unwrap()), None);
        assert_eq!(baseline_start(i32::MIN), None);
    }
    #[test]
    fn bearings() {
        assert!((qibla(40.7128, -74.0059).unwrap() - 58.48).abs() < 0.01);
        assert_eq!(qibla(f64::NAN, 0.0), None);
        assert_eq!(heading_error(1., 359.), Some(2.));
        assert_eq!(heading_error(0., 180.), Some(-180.));
        assert_eq!(heading_error(360., 1.), None);
    }
    #[test]
    fn boundaries() {
        assert_eq!([0, 1, 200, 201].map(reading_minutes), [0, 1, 1, 2]);
        assert_eq!(verse_index(12, 30), Some(359));
        assert_eq!(verse_index(0, 1), None);
    }
}
