#[derive(uniffi::Record)]
pub struct MatchScore {
    pub missing: i32,
    pub fragments: i32,
    pub distance: i32,
}

fn close(word: &str, query: &str) -> bool {
    let b: Vec<_> = query.chars().collect();
    if b.len() < 5 {
        return false;
    }
    let a: Vec<_> = word.chars().collect();
    if a.len().abs_diff(b.len()) > 1 {
        return false;
    }
    let first = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    if a.len() != b.len() {
        let (long, short) = if a.len() > b.len() { (a, b) } else { (b, a) };
        return long[first + 1..] == short[first..];
    }
    if first == a.len() {
        return false;
    }
    a[first + 1..] == b[first + 1..]
        || (first + 1 < a.len()
            && a[first] == b[first + 1]
            && a[first + 1] == b[first]
            && a[first + 2..] == b[first + 2..])
}

/// Inputs are already tokenized and folded by the index-specific reader.
#[uniffi::export]
pub fn rank_words(words: Vec<String>, query: Vec<String>, tier: i32) -> Option<MatchScore> {
    if words.is_empty() || query.is_empty() {
        return None;
    }
    let mut events = Vec::new();
    let (mut missing, mut corrections, mut fragments) = (0usize, 0usize, 0);
    for (id, term) in query.iter().enumerate() {
        let before = events.len();
        for (i, w) in words.iter().enumerate() {
            if w == term {
                events.push((i, id))
            }
        }
        if events.len() > before {
            continue;
        }
        for (i, w) in words.iter().enumerate() {
            if w.contains(term) {
                events.push((i, id))
            }
        }
        if events.len() > before {
            fragments += 1;
            continue;
        }
        for (i, w) in words.iter().enumerate() {
            if close(w, term) {
                events.push((i, id))
            }
        }
        if events.len() > before {
            corrections += 1
        } else {
            missing += 1
        }
    }
    if tier == 2
        && (query.iter().any(|t| t.chars().count() < 3)
            || missing + corrections > 1
            || (missing != 0 && query.len() < 3))
    {
        return None;
    }
    // Tightest span containing every matched term, including repeated query terms.
    events.sort_unstable();
    let mut counts = vec![0; query.len()];
    let (mut left, mut covered, mut distance) = (0, 0, i32::MAX);
    for &(end, id) in &events {
        if counts[id] == 0 {
            covered += 1
        }
        counts[id] += 1;
        while covered == query.len() - missing {
            let (start, key) = events[left];
            distance = distance.min((end - start) as i32);
            counts[key] -= 1;
            if counts[key] == 0 {
                covered -= 1
            }
            left += 1;
        }
    }
    Some(MatchScore {
        missing: (missing + corrections) as i32,
        fragments,
        distance,
    })
}
#[test]
fn edits() {
    assert!(close("world", "wrold"));
    assert!(close("worl", "world"));
    assert!(!close("worst", "world"));
    assert!(!close("wrod", "word"));
}
