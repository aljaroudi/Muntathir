import { expect, test } from "bun:test";
import { formatFigures, upsertFigure, type FiguresFile } from "./figures.ts";

const file = Bun.file(`${import.meta.dir}/../../../shared/figures/figures.json`);
const text = await file.text();
const data: FiguresFile = JSON.parse(text);
const groupOf = (d: FiguresFile, id: string) =>
  d.browser_groups.filter((g) => g.figure_ids.includes(id)).map((g) => g.id);

test("saving an unchanged figure leaves the file byte for byte", () => {
  const person = data.people[0]!;
  const [group] = groupOf(data, person.id);
  expect(formatFigures(upsertFigure(data, { person, group: group!, isNew: false }))).toBe(text);
});

test("a new figure lands in exactly one group, and can move to another", () => {
  const person = {
    id: "test-figure",
    display_names: { en: "Test" },
    names: {},
    birth_dates: [],
    death_dates: [],
  };
  const [first, second] = data.browser_groups;
  const added = upsertFigure(data, { person, group: first!.id, isNew: true });
  expect(added.people.at(-1)).toEqual(person);
  expect(groupOf(added, person.id)).toEqual([first!.id]);
  expect(first!.figure_ids.includes(person.id)).toBe(false);
  const moved = upsertFigure(added, { person, group: second!.id, isNew: false });
  expect(groupOf(moved, person.id)).toEqual([second!.id]);
});

test("unchecking verified leaves the key out", () => {
  const person = { ...data.people[0]!, verified: false as unknown as true };
  const [group] = groupOf(data, person.id);
  const saved = upsertFigure(data, { person, group: group!, isNew: false }).people[0]!;
  expect("verified" in saved).toBe(false);
});

test("rejects taken and malformed IDs, unknown groups and schema errors", () => {
  const person = data.people[0]!;
  const [group] = groupOf(data, person.id);
  expect(() => upsertFigure(data, { person, group: group!, isNew: true })).toThrow(/already/);
  const fresh = { ...person, id: "Bad ID" };
  expect(() => upsertFigure(data, { person: fresh, group: group!, isNew: true })).toThrow(/ID/);
  expect(() => upsertFigure(data, { person, group: "nope", isNew: false })).toThrow(/group/);
  const broken = { ...person, display_names: {} };
  expect(() => upsertFigure(data, { person: broken, group: group!, isNew: false })).toThrow();
});
