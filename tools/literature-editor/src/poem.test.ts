import { expect, test } from "bun:test";
import { formatReciters, newPoem, parseReciters, validate } from "./poem.ts";
import type { Note } from "./poem.ts";

const read = (path: string) => Bun.file(`${import.meta.dir}/../../../shared/${path}`).json();
const fixture = await read("fixtures/bilingual-poem.json");
const figures = new Set<string>(
  (await read("figures/figures.json")).people
    .filter((p: { verified: boolean }) => p.verified)
    .map((p: { id: string }) => p.id),
);

test("drafts may be incomplete, exports require text, valid language tags and resolved links", () => {
  expect(validate(newPoem(), false).editions).toHaveLength(1);
  expect(() => validate(newPoem(), true, figures)).toThrow();
  expect(validate(fixture, true, figures)).toEqual(fixture);
  expect(() => validate(fixture, true, new Set())).toThrow();
  const invalid = structuredClone(fixture);
  invalid.editions[0].runs[1].noteIDs.push("missing");
  expect(() => validate(invalid, true, figures)).toThrow();
});

test("editor examples export with verified Figure references", async () => {
  for (const id of ["madaris-ayat", "ghayr-husayn"]) {
    const example = validate(await read("literature/" + id + ".poem.json"), true, figures);
    expect(example.id).toBe(id);
    const text = example.editions[0]!.runs.map(({ text }) => text).join("");
    expect(text.split("\n\n")).toHaveLength(id === "madaris-ayat" ? 120 : 7);
    expect(example.people.some((person) => person.figureID === "husayn-ibn-ali")).toBe(true);
  }
});

test("a person note may link a phrase to a person without text", () => {
  const poem = structuredClone(fixture);
  const notes: Note[] = Object.values(poem.editions[0].notes);
  const person = notes.find((n) => n.kind === "person")!;
  const other = notes.find((n) => n.kind !== "person")!;
  person.body = "";
  expect(validate(poem, true, figures)).toBe(poem);
  other.body = "";
  expect(() => validate(poem, true, figures)).toThrow();
});

test("reciters are optional, each with a name and an optional web link", () => {
  const poem = structuredClone(fixture);
  delete poem.reciters;
  expect(validate(poem, true, figures)).toBe(poem);
  poem.reciters = parseReciters("باسم الكربلائي https://example.com/a.mp3\n\n  محمد  ");
  expect(poem.reciters).toEqual([
    { name: "باسم الكربلائي", url: "https://example.com/a.mp3" },
    { name: "محمد" },
  ]);
  expect(formatReciters(poem.reciters)).toBe("باسم الكربلائي https://example.com/a.mp3\nمحمد");
  expect(validate(poem, true, figures)).toBe(poem);
  poem.reciters = [{ name: "x", url: "javascript:alert(1)" }];
  expect(() => validate(poem, true, figures)).toThrow();
  poem.reciters = [{ name: " " }];
  expect(() => validate(poem, true, figures)).toThrow();
});

test("each edition may carry a description of the poem", () => {
  const poem = structuredClone(fixture);
  expect(poem.editions[0].description).toBeString();
  delete poem.editions[0].description;
  expect(validate(poem, true, figures)).toBe(poem);
  poem.editions[0].description = 3;
  expect(() => validate(poem, true, figures)).toThrow();
});

test("speaker parts name a person and cover whole lines", () => {
  const poem = structuredClone(fixture);
  expect(validate(poem, true, figures)).toBe(poem);
  const runs = poem.editions[1].runs;
  runs[1].speakerID = "nobody";
  expect(() => validate(poem, true, figures)).toThrow("Choose a person for the speaker.");
  runs[1].speakerID = "ali";
  // Starting mid-line: "Light\n\nLight " | "for " …
  runs.splice(1, 1, { text: "Light " }, { text: "for ", speakerID: "ali" });
  expect(() => validate(poem, true, figures)).toThrow("start at the beginning of a line");
  // Ending mid-line.
  const ending = structuredClone(fixture);
  delete ending.editions[1].runs[4].speakerID;
  expect(() => validate(ending, true, figures)).toThrow("end at the end of a line");
});

test("an addressee belongs to a speaker part, which then covers whole lines to one person", () => {
  const poem = structuredClone(fixture);
  const runs = poem.editions[1].runs;
  for (const run of runs.slice(1)) run.addresseeID = "nobody";
  expect(() => validate(poem, true, figures)).toThrow("Only a speaker part can address someone.");
  for (const run of runs.slice(1)) run.addresseeID = "traveller";
  delete runs[2].addresseeID;
  // Changing addressee mid-line splits the part mid-line.
  expect(() => validate(poem, true, figures)).toThrow("end at the end of a line");
  for (const run of runs) delete run.addresseeID;
  expect(validate(poem, true, figures)).toBe(poem);
  const lone = structuredClone(fixture);
  delete lone.editions[1].runs[1].speakerID;
  lone.editions[1].runs.splice(0, 2, { text: "Light\n\nLight for ", addresseeID: "ali" });
  expect(() => validate(lone, true, figures)).toThrow("Only a speaker part can address someone.");
});

test("who the poem is about names people in the poem, once each", () => {
  const poem = structuredClone(fixture);
  expect(poem.subjectIDs).toEqual(["ali"]);
  poem.subjectIDs.push("traveller");
  expect(validate(poem, true, figures)).toBe(poem);
  poem.subjectIDs.push("ali");
  expect(() => validate(poem, true, figures)).toThrow("subjectIDs");
  poem.subjectIDs = ["nobody"];
  expect(() => validate(poem, true, figures)).toThrow("Choose a person for who the poem is about.");
  poem.subjectIDs = [];
  expect(() => validate(poem, true, figures)).toThrow("subjectIDs");
  delete poem.subjectIDs;
  expect(validate(poem, true, figures)).toBe(poem);
});

test("category and mentions survive export and must resolve to unique people including subjects", () => {
  const poem = structuredClone(fixture);
  poem.category = "ritha";
  const saved = JSON.stringify(validate(poem, true, figures));
  expect(validate(JSON.parse(saved), false)).toEqual(poem);
  poem.category = "other";
  expect(() => validate(poem, true, figures)).toThrow("category");
  poem.category = "madh";
  for (const ids of [[], ["ali", "ali"], ["ali", "unknown"]]) {
    poem.mentionedIDs = ids;
    expect(() => validate(poem, true, figures)).toThrow(/mention/);
  }
  delete poem.mentionedIDs;
  expect(() => validate(poem, true, figures)).toThrow("mentionedIDs");
});

test("every shipped poem follows poem.schema.json and resolves its references", async () => {
  const library = `${import.meta.dir}/../../../shared/literature`;
  const names = await Array.fromAsync(new Bun.Glob("*.poem.json").scan(library));
  expect(names.length).toBeGreaterThan(0);
  for (const name of names) {
    const poem = await Bun.file(`${library}/${name}`).json();
    expect(() => validate(poem, true, figures), name).not.toThrow();
  }
});

test("the schema rejects misshapen notes with where they are", () => {
  const poem = structuredClone(fixture);
  const [id, note] = Object.entries<any>(poem.editions[0].notes).find(
    ([, n]) => n.kind !== "person",
  )!;
  note.personIDs = ["ali"];
  expect(() => validate(poem, true, figures)).toThrow(`editions/0/notes/${id}`);
  const person = structuredClone(fixture);
  const p = Object.values<any>(person.editions[0].notes).find((n) => n.kind === "person")!;
  p.personIDs = [];
  expect(() => validate(person, true, figures)).toThrow("personIDs");
});
