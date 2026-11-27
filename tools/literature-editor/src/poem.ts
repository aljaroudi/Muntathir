// The shape of a *.poem.json file, and the checks both the browser and the server run on it.

export type Note = {
  kind: "general" | "person" | "meaning";
  body: string;
  personID?: string;
};
export type Run = { text: string; noteIDs?: string[]; speakerID?: string };
export type Edition = {
  runs: Run[];
  notes: Record<string, Note>;
  language: string;
  source: string;
  translator: string;
  /** What the poem is about and why it matters: its backstory, in this edition's language. */
  description?: string;
};
export type Person = { id: string; name?: string; figureID?: string };
export type Reciter = { name: string; url?: string };
export type Poem = {
  id: string;
  title: string;
  authors: string[];
  /** Who recited the poem, with an optional link to the recording. */
  reciters?: Reciter[];
  people: Person[];
  editions: Edition[];
};

/** File names under shared/literature, without ".poem.json". */
export const fileName = /^[a-z0-9]+(-[a-z0-9]+)*$/;

export const kinds = { person: "Person", meaning: "Word meaning", general: "General note" };

/** Works on LAN http too: browsers only expose crypto.randomUUID in a secure context. */
export function uuid() {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = (bytes[6]! & 0x0f) | 0x40;
  bytes[8] = (bytes[8]! & 0x3f) | 0x80;
  const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
  return [
    hex.slice(0, 8),
    hex.slice(8, 12),
    hex.slice(12, 16),
    hex.slice(16, 20),
    hex.slice(20),
  ].join("-");
}

export const newEdition = (language: string): Edition => ({
  language,
  translator: "",
  source: "",
  runs: [{ text: "" }],
  notes: {},
});
export const newPoem = (): Poem => ({
  id: uuid(),
  title: "",
  authors: [],
  people: [],
  editions: [newEdition("ar")],
});

/** "Name https://…" per line → reciters. The link is optional. */
export function parseReciters(text: string): Reciter[] {
  return text
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean)
    .map((line) => {
      const match = line.match(/^(.*?)\s+(https?:\/\/\S+)$/);
      return match ? { name: match[1]!.trim(), url: match[2] } : { name: line };
    });
}
export const formatReciters = (reciters: Reciter[] = []) =>
  reciters.map((r) => (r.url ? r.name + " " + r.url : r.name)).join("\n");

/**
 * Throws the first problem with a poem. Drafts may be incomplete; `finished` poems must be
 * ready to ship, with every linked Figure among the verified `figures`.
 */
export function validate(data: unknown, finished: boolean, figures: Set<string> = new Set()): Poem {
  // Untrusted JSON: every field is checked below before it is returned as a Poem.
  const poem = data as any;
  const check: (ok: unknown, message: string) => asserts ok = (ok, message) => {
    if (!ok) throw Error(message);
  };
  const string = (v: unknown): v is string => typeof v === "string";
  const filled = (v: unknown) => string(v) && !!v.trim();
  const link = (v: unknown) =>
    string(v) && URL.canParse(v) && /^https?:$/.test(new URL(v).protocol);
  check(
    filled(poem.id) && /^[a-zA-Z0-9_-]+$/.test(poem.id) && string(poem.title),
    "Invalid poem ID or title.",
  );
  check(Array.isArray(poem.authors) && poem.authors.every(filled), "Invalid author list.");
  check(!finished || filled(poem.title), "Enter a title before exporting.");
  check(
    poem.reciters == null ||
      (Array.isArray(poem.reciters) &&
        poem.reciters.every((r: any) => filled(r?.name) && (r.url == null || link(r.url)))),
    "Each reciter needs a name, and a link must be a web address.",
  );
  check(
    Array.isArray(poem.people) && Array.isArray(poem.editions) && poem.editions.length,
    "Missing people or editions.",
  );
  const ids = new Set<string>();
  const linked = new Set();
  for (const person of poem.people) {
    check(
      filled(person.id) && (person.figureID != null || filled(person.name)) && !ids.has(person.id),
      "Invalid or duplicate person.",
    );
    if (person.figureID != null) {
      check(
        filled(person.figureID) && !linked.has(person.figureID),
        "Duplicate or invalid Figure link.",
      );
      check(!finished || figures.has(person.figureID), "A linked Figure is unavailable.");
      linked.add(person.figureID);
    }
    ids.add(person.id);
  }
  const languages = new Set();
  for (const edition of poem.editions) {
    check(
      string(edition.language) &&
        string(edition.source) &&
        string(edition.translator) &&
        (edition.description == null || string(edition.description)),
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
          filled(id) &&
            !used.has(id) &&
            Object.hasOwn(edition.notes, id) &&
            (!finished || filled(run.text)),
          "Invalid phrase anchor.",
        );
        used.add(id);
      }
    }
    check(
      !finished || edition.runs.some((run: any) => filled(run.text)),
      "Each edition needs poem text.",
    );
    // Speaker parts (لسان الحال): runs in a row with the same speakerID, covering whole lines.
    const full = edition.runs.map((run: any) => run.text).join("");
    let offset = 0;
    edition.runs.forEach((run: any, i: number) => {
      check(run.speakerID == null || ids.has(run.speakerID), "Choose a person for the speaker.");
      const before = edition.runs[i - 1]?.speakerID;
      if (run.speakerID != null && run.speakerID !== before)
        check(
          offset === 0 || full[offset - 1] === "\n",
          "A speaker part must start at the beginning of a line.",
        );
      offset += run.text.length;
      const after = edition.runs[i + 1]?.speakerID;
      if (run.speakerID != null && run.speakerID !== after)
        check(
          offset === full.length || full[offset] === "\n",
          "A speaker part must end at the end of a line.",
        );
    });
    for (const [id, note] of Object.entries<any>(edition.notes)) {
      check(
        used.has(id) &&
          Object.hasOwn(kinds, note.kind) &&
          (note.kind === "person" ? string(note.body) : filled(note.body)),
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
