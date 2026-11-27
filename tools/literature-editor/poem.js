export const kinds = { person: "Person", meaning: "Word meaning", general: "General note" };
export const newEdition = (language) => ({
  language,
  translator: "",
  source: "",
  runs: [{ text: "" }],
  notes: {},
});
export const newPoem = () => ({
  id: crypto.randomUUID(),
  title: "",
  authors: [],
  people: [],
  editions: [newEdition("ar")],
});

// Selection offsets are temporary browser UTF-16 boundaries. Persist the selected text itself.
export function annotate(edition, index, start, end, note) {
  const run = edition.runs[index];
  if (!run || start < 0 || end > run.text.length || !run.text.slice(start, end).trim())
    throw Error("Select the phrase you want to annotate.");
  if (run.noteIDs?.length && (start !== 0 || end !== run.text.length))
    throw Error("Select the whole marked phrase to add another note.");
  const id = crypto.randomUUID();
  const marked = { text: run.text.slice(start, end), noteIDs: [...(run.noteIDs ?? []), id] };
  edition.runs.splice(
    index,
    1,
    ...[{ text: run.text.slice(0, start) }, marked, { text: run.text.slice(end) }].filter((r) => r.text),
  );
  edition.notes[id] = note;
  return edition.runs.indexOf(marked);
}

export function validate(poem, finished, figures) {
  const check = (ok, message) => {
    if (!ok) throw Error(message);
  };
  const string = (v) => typeof v === "string";
  const filled = (v) => string(v) && !!v.trim();
  check(
    filled(poem.id) && /^[a-zA-Z0-9_-]+$/.test(poem.id) && string(poem.title),
    "Invalid poem ID or title.",
  );
  check(Array.isArray(poem.authors) && poem.authors.every(filled), "Invalid author list.");
  check(!finished || filled(poem.title), "Enter a title before exporting.");
  check(
    Array.isArray(poem.people) && Array.isArray(poem.editions) && poem.editions.length,
    "Missing people or editions.",
  );
  const ids = new Set();
  const linked = new Set();
  for (const person of poem.people) {
    check(filled(person.id) && (person.figureID != null || filled(person.name)) && !ids.has(person.id), "Invalid or duplicate person.");
    if (person.figureID != null) {
      check(filled(person.figureID) && !linked.has(person.figureID), "Duplicate or invalid Figure link.");
      check(!finished || figures.has(person.figureID), "A linked Figure is unavailable.");
      linked.add(person.figureID);
    }
    ids.add(person.id);
  }
  const languages = new Set();
  for (const edition of poem.editions) {
    check(
      string(edition.language) && string(edition.source) && string(edition.translator),
      "Invalid edition credits.",
    );
    if (finished) {
      const [lang] = Intl.getCanonicalLocales(edition.language);
      check(lang && !languages.has(lang), "Each edition needs its own language.");
      languages.add(lang);
    }
    check(
      Array.isArray(edition.runs) &&
        edition.runs.length &&
        edition.notes &&
        typeof edition.notes === "object" &&
        !Array.isArray(edition.notes),
      "Invalid edition.",
    );
    const used = new Set();
    for (const run of edition.runs) {
      check(
        string(run.text) && (run.noteIDs === undefined || Array.isArray(run.noteIDs)),
        "Invalid text run.",
      );
      for (const id of run.noteIDs ?? []) {
        check(
          filled(id) && !used.has(id) && Object.hasOwn(edition.notes, id) && (!finished || filled(run.text)),
          "Invalid phrase anchor.",
        );
        used.add(id);
      }
    }
    check(!finished || edition.runs.some((run) => filled(run.text)), "Each edition needs poem text.");
    for (const [id, note] of Object.entries(edition.notes)) {
      check(
        used.has(id) && Object.hasOwn(kinds, note.kind) && filled(note.body),
        "Invalid or unattached note.",
      );
      check(
        note.kind === "person" ? ids.has(note.personID) : note.personID == null,
        "Choose a person for the note.",
      );
    }
  }
  return poem;
}
