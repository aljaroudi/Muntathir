use unicode_normalization::UnicodeNormalization;

/// Dictionary keys preserve hamza seats for exact matches and fold them for fallback.
#[uniffi::export]
pub fn dictionary_key(text: String, fold: bool) -> String {
    let text = text
        .nfkc()
        .collect::<String>()
        .replace("ىٰ", "ى")
        .replace('ٰ', "ا");
    let letters: Vec<char> = text
        .chars()
        .filter(|c| !matches!(c,'ؐ'..='ؚ'|'ـ'|'ً'..='ٰ'|'ۖ'..='ۭ'))
        .collect();
    let mut result = String::new();
    let mut i = 0;
    while i < letters.len() {
        let mut c = letters[i];
        i += 1;
        if c == 'ء'
            && letters.get(i) == Some(&'ا')
            && letters
                .get(i + 1)
                .is_some_and(|v| v.is_alphanumeric() || *v == '_')
        {
            c = 'آ';
            i += 1;
        }
        let standard = match c {
            'ٱ' => 'ا',
            'ة' => 'ه',
            'ک' => 'ك',
            'ی' => 'ي',
            'ء'..='غ' | 'ف'..='ي' => c,
            _ => continue,
        };
        result.push(if fold {
            match standard {
                'أ' | 'إ' | 'آ' => 'ا',
                'ى' | 'ئ' => 'ي',
                'ؤ' => 'و',
                _ => standard,
            }
        } else {
            standard
        });
    }
    result
}

#[uniffi::export]
pub fn dictionary_stems(word: String) -> Vec<String> {
    let mut found = Vec::new();
    let mut add = |s: &str| {
        if s.chars().count() >= 3 && !found.iter().any(|v| v == s) {
            found.push(s.to_owned());
        }
    };
    for conjunction in ["", "و", "ف"] {
        let Some(rest) = word.strip_prefix(conjunction) else {
            continue;
        };
        for attached in ["", "ب", "ك", "ل", "ال", "بال", "كال", "لل"] {
            let Some(stem) = rest.strip_prefix(attached) else {
                continue;
            };
            if attached == "لل" {
                add(&format!("ال{stem}"));
                continue;
            }
            let article = attached.ends_with("ال");
            if article && stem.starts_with("ال") {
                continue;
            }
            if !conjunction.is_empty() || !attached.is_empty() {
                add(stem)
            }
            if article || stem.starts_with("ال") {
                continue;
            }
            for pronoun in [
                "ه", "ها", "هما", "هم", "هن", "ك", "كما", "كم", "كن", "ي", "نا", "ني",
            ] {
                if let Some(base) = stem.strip_suffix(pronoun) {
                    add(base)
                }
            }
        }
    }
    found.sort_by_key(|s| std::cmp::Reverse(s.chars().count()));
    found
}

#[test]
fn dictionary_fixtures() {
    let data: serde_json::Value =
        serde_json::from_str(include_str!("../../fixtures/lexicon-normalize.json")).unwrap();
    for row in data["words"].as_array().unwrap() {
        for (fold, key) in [(false, "spell"), (true, "normalize")] {
            assert_eq!(
                dictionary_key(row["text"].as_str().unwrap().into(), fold),
                row[key],
                "{row}"
            );
        }
    }
}
