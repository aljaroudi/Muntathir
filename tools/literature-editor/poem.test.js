import { expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { annotate, newPoem, validate } from "./poem.js";

const read = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8"));
const fixture = read("../../shared/fixtures/bilingual-poem.json");
const figures = new Set(
  read("../../shared/figures/figures.json")
    .people.filter((p) => p.verified)
    .map((p) => p.id),
);

test("annotate the second occurrence, round-trip both editions, then edit the surrounding text", () => {
  const poem = structuredClone(fixture);
  const edition = poem.editions[0];
  const original = edition.runs.map((r) => r.text).join("");
  const phrase = edition.runs[1].text;
  edition.runs = [{ text: original }];
  edition.notes = {};
  const start = original.indexOf(phrase, phrase.length);
  const marked = annotate(edition, 0, start, start + phrase.length, fixture.editions[0].notes.word);
  annotate(edition, marked, 0, phrase.length, fixture.editions[0].notes.image);
  expect(edition.runs[0]).toEqual({ text: phrase + "\n\n" });
  edition.runs[0].text += " ";
  edition.runs[marked].text += "!";
  const opened = validate(JSON.parse(JSON.stringify(poem)), true, figures);
  expect(opened.editions[0].runs[marked].noteIDs.map((id) => edition.notes[id].kind)).toEqual([
    "meaning",
    "general",
  ]);
  expect(opened.editions[1]).toEqual(fixture.editions[1]);
  expect(opened.authors).toEqual(fixture.authors);
});

test("drafts may be incomplete, exports require text, valid language tags and resolved links", () => {
  expect(validate(newPoem(), false).editions).toHaveLength(1);
  expect(() => validate(newPoem(), true, figures)).toThrow();
  expect(validate(fixture, true, figures)).toEqual(fixture);
  expect(() => validate(fixture, true, new Set())).toThrow();
  const invalid = structuredClone(fixture);
  invalid.editions[0].runs[1].noteIDs.push("missing");
  expect(() => validate(invalid, true, figures)).toThrow();
});

test("editor examples export with verified Figure references", () => {
  for (const id of ["madaris-ayat", "ghayr-husayn"]) {
    const example = validate(read("../../shared/literature/" + id + ".poem.json"), true, figures);
    expect(example.id).toBe(id);
    const text = example.editions[0].runs.map(({ text }) => text).join("");
    expect(text.split("\n\n")).toHaveLength(id === "madaris-ayat" ? 120 : 7);
    expect(example.people.some((person) => person.figureID === "husayn-ibn-ali")).toBe(true);
  }
});
