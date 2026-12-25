use super::{FIRST, STARTS, baseline_start};

/// Parallel, sorted arrays of month indices and confirmed civil days.
/// Reject incompatible anchors before walking the gap between them.
#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn corrected_start(month: i32, indices: Vec<i32>, days: Vec<i32>) -> Option<i32> {
    let baseline = baseline_start(month)?;
    if indices.is_empty() && days.is_empty() {
        return Some(baseline);
    }
    if indices.len() != days.len() {
        return None;
    }
    for (i, &index) in indices.iter().enumerate() {
        if days[i].abs_diff(baseline_start(index)?) > 7 {
            return None;
        }
        if i > 0 {
            let span = index - indices[i - 1];
            if span <= 0 || !(29 * span..=30 * span).contains(&(days[i] - days[i - 1])) {
                return None;
            }
        }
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
