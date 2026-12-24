// The shape of a *.poem.json file, and the checks both the browser and the server run on it.
// shared/literature/poem.schema.json is the format; the types here mirror it.

import { Ajv2020, type ErrorObject } from "ajv/dist/2020.js";
import schema from "../../../shared/literature/poem.schema.json";

const matchesSchema = new Ajv2020({ allErrors: false }).compile(schema);

/** The first schema error, said where it is: "editions/0/notes/x: must have required property 'body'". */
export function schemaError(errors: ErrorObject[] | null | undefined) {
  const e = errors?.[0];
  if (!e) return "Invalid poem.";
  return (e.instancePath.slice(1) || "poem") + ": " + e.message;
}

export type Note = {
  kind: "general" | "person" | "meaning";
  body: string;
  /** Who a person note is about: ids in the poem’s people, at least one. */
  personIDs?: string[];
};
export type Run = {
  text: string;
  noteIDs?: string[];
  speakerID?: string;
  /** Who the speaker addresses in this part: an id in the poem’s people. Only with speakerID. */
  addresseeID?: string;
};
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
  category: "ritha" | "madh";
  mentionedIDs: string[];
  /** Who recited the poem, with an optional link to the recording. */
  reciters?: Reciter[];
  /** Who the poem is about: ids in the poem’s people. */
  subjectIDs?: string[];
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
  category: "ritha",
  mentionedIDs: [],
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
  if (!matchesSchema(data)) throw Error(schemaError(matchesSchema.errors));
  // The schema has checked the shape; what's left is how the parts refer to each other.
  const poem = data as any;
  const check: (ok: unknown, message: string) => asserts ok = (ok, message) => {
    if (!ok) throw Error(message);
  };
  const filled = (v: unknown) => typeof v === "string" && !!v.trim();
  check(!finished || filled(poem.title), "Enter a title before exporting.");
  check(
    (poem.reciters ?? []).every((r: Reciter) => r.url == null || URL.canParse(r.url)),
    "A reciter link must be a web address.",
  );
  const ids = new Set<string>();
  const linked = new Set();
  for (const person of poem.people) {
    check(!ids.has(person.id), "Duplicate person.");
    if (person.figureID != null) {
      check(!linked.has(person.figureID), "Duplicate Figure link.");
      check(!finished || figures.has(person.figureID), "A linked Figure is unavailable.");
      linked.add(person.figureID);
    }
    ids.add(person.id);
  }
  check(
    (poem.subjectIDs ?? []).every((id: string) => ids.has(id)),
    "Choose a person for who the poem is about.",
  );
  check(
    poem.mentionedIDs.every((id: string) => ids.has(id)),
    "Choose an existing person for each mention.",
  );
  check(
    (poem.subjectIDs ?? []).every((id: string) => poem.mentionedIDs.includes(id)),
    "Every subject must be included in mentionedIDs.",
  );
  const languages = new Set();
  for (const edition of poem.editions) {
    if (finished) {
      const [lang] = Intl.getCanonicalLocales(edition.language);
      check(lang && !languages.has(lang), "Each edition needs its own language.");
      languages.add(lang);
    }
    const used = new Set();
    for (const run of edition.runs) {
      for (const id of run.noteIDs ?? []) {
        check(
          !used.has(id) && Object.hasOwn(edition.notes, id) && (!finished || filled(run.text)),
          "Invalid phrase anchor.",
        );
        used.add(id);
      }
    }
    check(
      !finished || edition.runs.some((run: any) => filled(run.text)),
      "Each edition needs poem text.",
    );
    // Speaker parts (لسان الحال): runs in a row with the same speaker and addressee, covering whole lines.
    const full = edition.runs.map((run: any) => run.text).join("");
    const part = (run: any) =>
      run?.speakerID == null ? undefined : run.speakerID + "\u0000" + (run.addresseeID ?? "");
    let offset = 0;
    edition.runs.forEach((run: any, i: number) => {
      check(run.speakerID == null || ids.has(run.speakerID), "Choose a person for the speaker.");
      check(
        run.addresseeID == null || (run.speakerID != null && ids.has(run.addresseeID)),
        "Only a speaker part can address someone.",
      );
      const voice = part(run);
      if (voice != null && voice !== part(edition.runs[i - 1]))
        check(
          offset === 0 || full[offset - 1] === "\n",
          "A speaker part must start at the beginning of a line.",
        );
      offset += run.text.length;
      if (voice != null && voice !== part(edition.runs[i + 1]))
        check(
          offset === full.length || full[offset] === "\n",
          "A speaker part must end at the end of a line.",
        );
    });
    for (const [id, note] of Object.entries<any>(edition.notes)) {
      check(used.has(id), "A note isn't attached to any phrase.");
      check(
        (note.personIDs ?? []).every((id: string) => ids.has(id)),
        "Choose a person for the note.",
      );
    }
  }
  return poem;
}
