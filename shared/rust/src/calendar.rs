use super::{FIRST, STARTS, baseline_start};

#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), derive(uniffi::Enum))]
#[derive(PartialEq, Debug, Copy, Clone)]
pub enum CorrectionStatus {
    Valid,
    InvalidDate,
    ConflictingMonths,
}

#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn validate_corrections(indices: Vec<i32>, days: Vec<i32>) -> CorrectionStatus {
    validate(&indices, &days)
}

fn validate(indices: &[i32], days: &[i32]) -> CorrectionStatus {
    use CorrectionStatus::*;
    if indices.len() != days.len() {
        return InvalidDate;
    }
    for (i, &index) in indices.iter().enumerate() {
        if baseline_start(index).is_none_or(|start| days[i].abs_diff(start) > 7) {
            return InvalidDate;
        }
        if i > 0 {
            let span = index - indices[i - 1];
            if span <= 0 || !(29 * span..=30 * span).contains(&(days[i] - days[i - 1])) {
                return ConflictingMonths;
            }
        }
    }
    Valid
}

#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn corrected_start(month: i32, indices: Vec<i32>, days: Vec<i32>) -> Option<i32> {
    let baseline = baseline_start(month)?;
    if validate(&indices, &days) != CorrectionStatus::Valid {
        return None;
    }
    if indices.is_empty() {
        return Some(baseline);
    }
    let right = indices.partition_point(|&index| index <= month);
    if right == 0 {
        let mut end = days[0];
        for i in (month..indices[0]).rev() {
            let candidate = baseline_start(i)?;
            end = if (29..=30).contains(&(end - candidate)) {
                candidate
            } else {
                end - (baseline_start(i + 1)? - candidate)
            };
        }
        return Some(end);
    }
    let mut start = days[right - 1];
    for i in indices[right - 1]..month {
        let offset = (i - FIRST) as usize;
        let mut length = STARTS[offset + 1] - STARTS[offset];
        if right < indices.len() {
            let remaining = indices[right] - i - 1;
            let gap = days[right] - start;
            length = length.clamp(gap - 30 * remaining, gap - 29 * remaining);
        } else {
            let gap = STARTS[offset + 1] - start;
            if (29..=30).contains(&gap) {
                length = gap
            }
        }
        start += length;
    }
    Some(start)
}

#[test]
fn respects_anchors_and_rejects_conflicts() {
    assert_eq!(validate(&[FIRST], &[]), CorrectionStatus::InvalidDate);
    assert_eq!(
        validate(&[FIRST], &[STARTS[0] + 8]),
        CorrectionStatus::InvalidDate
    );
    assert_eq!(
        validate(&[FIRST, FIRST + 1], &[STARTS[0], STARTS[0] + 31]),
        CorrectionStatus::ConflictingMonths
    );
    let start = STARTS[5];
    let corrected = |i| {
        corrected_start(
            FIRST + i,
            vec![FIRST + 5, FIRST + 7],
            vec![start, start + 60],
        )
    };
    assert_eq!(corrected(6), Some(start + 30));
    assert_eq!(corrected(7), Some(start + 60));
    assert_eq!(corrected_start(FIRST, vec![FIRST], vec![i32::MAX]), None);
    assert_eq!(
        corrected_start(
            FIRST,
            vec![FIRST, FIRST + 1],
            vec![STARTS[0], STARTS[0] + 31]
        ),
        None
    );
}
