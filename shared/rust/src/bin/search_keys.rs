use std::io::{self, BufRead, Write};
fn main() -> io::Result<()> {
    let mut output = io::BufWriter::new(io::stdout().lock());
    for line in io::stdin().lock().lines() {
        let mut batch: Vec<String> = serde_json::from_str(&line?)?;
        for value in &mut batch {
            *value = muntathir_core::search_key(std::mem::take(value));
        }
        serde_json::to_writer(&mut output, &batch)?;
        writeln!(output)?;
        output.flush()?;
    }
    Ok(())
}
