use unicode_normalization::{UnicodeNormalization, char::is_combining_mark};

/// Search keys for both Qdrant ingestion and API queries. Display text is untouched.
#[cfg_attr(target_arch = "wasm32", wasm_bindgen::prelude::wasm_bindgen)]
#[cfg_attr(not(target_arch = "wasm32"), uniffi::export)]
pub fn search_key(text: String) -> String {
    text.nfkd()
        .filter(|&c| !is_combining_mark(c) && !matches!(c, 'ـ' | '\u{06d6}'..='\u{06ed}'))
        .map(|c| match c {
            'أ' | 'إ' | 'آ' | 'ٱ' => 'ا',
            'ى' => 'ي',
            _ => c,
        })
        .collect::<String>()
        .to_lowercase()
}
#[test]
fn semantic_keys() {
    assert_eq!(search_key("إِنَّـمَا / CAFÉ ى".into()), "انما / cafe ي");
}

/// Markdown rendering stays in the host. Count tokens containing at least one letter.
#[cfg(not(target_arch = "wasm32"))]
#[uniffi::export]
pub fn reading_words(plain: String) -> i32 {
    plain
        .split_whitespace()
        .filter(|s| s.chars().any(char::is_alphabetic))
        .count() as i32
}
