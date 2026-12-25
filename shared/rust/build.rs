use std::{env, fs, path::PathBuf};
fn main() {
    println!("cargo:rerun-if-changed=../ummalqura.json");
    let table: serde_json::Value =
        serde_json::from_str(&fs::read_to_string("../ummalqura.json").unwrap()).unwrap();
    // Epoch anchor from shared/scripts/export-ummalqura.swift. Fail if its range changes.
    assert_eq!(table["first"]["year"], 1349);
    assert_eq!(table["first"]["month"], 12);
    assert_eq!(table["start"], "1931-04-19");
    let mut starts = vec![-14137];
    for digit in table["lengths"].as_str().unwrap().bytes() {
        let days = match digit {
            b'9' => 29,
            b'0' => 30,
            _ => panic!("invalid month length"),
        };
        starts.push(starts.last().unwrap() + days);
    }
    fs::write(
        PathBuf::from(env::var_os("OUT_DIR").unwrap()).join("months.rs"),
        format!("&{starts:?}"),
    )
    .unwrap();
}
