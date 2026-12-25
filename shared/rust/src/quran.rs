use std::collections::HashMap;

/// This fold matches the SQLite FTS packs. Never use the semantic index fold here.
#[uniffi::export]
pub fn quran_key(text: String) -> String {
    text.chars()
        .filter_map(|c| match c {
            'ؐ'..='ؚ' | 'ـ' | 'ً'..='ٟ' | 'ٰ' | 'ۖ'..='ۭ' => None,
            'آ' | 'أ' | 'إ' | 'ٱ' => Some('ا'),
            'ى' => Some('ي'),
            'ة' => Some('ه'),
            _ => Some(c),
        })
        .collect()
}

/// Generate bounded spelling alternatives. The caller checks them against its local vocabulary.
#[uniffi::export]
pub fn quran_candidates(key: String) -> HashMap<String, i32> {
    let mut found = HashMap::from([(key.clone(), 0)]);
    if !key.chars().any(|c| ('\u{600}'..='\u{6ff}').contains(&c)) {
        return found;
    }
    let positions: Vec<_> = key
        .match_indices('ا')
        .map(|(i, _)| i)
        .filter(|&i| i > 0 || !key.starts_with("ال"))
        .collect();
    let medial = positions.len() - usize::from(positions.first() == Some(&0));
    let options = &["ا", "", "و", "وا", "ءا"][..match medial {
        0..=3 => 5,
        4..=6 => 2,
        _ => 1,
    }];
    let mut add = |s: String, cost: i32| {
        found
            .entry(s)
            .and_modify(|n| *n = (*n).min(cost))
            .or_insert(cost);
    };
    if options.len() > 1 {
        for mut index in 1..options.len().pow(positions.len() as u32) {
            let mut spelling = String::new();
            let mut edits = 0;
            let mut last = 0;
            for &position in &positions {
                let pick = index % options.len();
                index /= options.len();
                if position == 0 && pick != 0 && options[pick] != "ءا" {
                    break;
                }
                spelling.push_str(&key[last..position]);
                spelling.push_str(options[pick]);
                last = position + 'ا'.len_utf8();
                edits += i32::from(pick != 0);
            }
            if last == 0 {
                continue;
            }
            spelling.push_str(&key[last..]);
            add(spelling, edits);
        }
    }
    let doubled: Vec<_> = found
        .iter()
        .filter(|(s, _)| s.contains("يي"))
        .map(|(s, n)| (s.replace("يي", "ي"), n + 1))
        .collect();
    for (s, n) in doubled {
        found.entry(s).and_modify(|v| *v = (*v).min(n)).or_insert(n);
    }
    for (word, n) in found.clone() {
        for (i, c) in word.char_indices() {
            let seat = match c {
                'و' => "ؤ",
                'ي' => "ئ",
                'ئ' | 'ؤ' => "ء",
                _ => continue,
            };
            let mut changed = word.clone();
            changed.replace_range(i..i + c.len_utf8(), seat);
            found
                .entry(changed)
                .and_modify(|v| *v = (*v).min(n + 1))
                .or_insert(n + 1);
        }
    }
    found.retain(|s, _| s == &key || s.chars().nth(1).is_some());
    found
}

#[test]
fn distinct_search_profiles() {
    assert_eq!(quran_key("ٱلصَّلَوٰة".into()), "الصلوه");
    assert_eq!(quran_candidates("الصلاة".into()).get("الصلوة"), Some(&1));
    assert_eq!(quran_candidates("الكتاب".into()).get("الكتب"), Some(&1));
}
