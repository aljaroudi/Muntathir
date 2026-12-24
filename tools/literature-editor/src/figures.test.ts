import { calendarEvents, calendarPath, renderCalendar } from "../../../shared/scripts/events.ts";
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
    gender: "male",
    birth: { dates: [] },
    death: { dates: [] },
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

test("date edits round-trip without losing evidence or changing visibility", () => {
  const person = structuredClone(data.people.find((p) => p.id === "muhammad-al-jawad")!);
  const [group] = groupOf(data, person.id);
  person.death.dates[0]!.day = 28;
  person.death.dates[0]!.status = "disputed";
  const saved = upsertFigure(data, { person, group: group!, isNew: false });
  expect(saved.people.find((p) => p.id === person.id)).toEqual(person);
  expect(calendarEvents(saved.people).find((e) => e.id === "jawad-death")?.day).toBe(28);
  person.death.dates[0]!.day = 31;
  expect(() => upsertFigure(data, { person, group: group!, isNew: false })).toThrow();
});

test("calendar matches shared inputs, including alternatives and corrected dates", async () => {
  expect(await Bun.file(calendarPath).text()).toBe(renderCalendar(data.people));
  const events = calendarEvents(data.people);
  const dates = (id: string) =>
    events
      .filter((e) => e.id === id || e.id.startsWith(id + "-"))
      .map((e) => [e.month, e.day, e.year]);
  expect(dates("jawad-death")).toEqual([[11, 29, 220]]);
  expect(dates("ridha-death")).toContainEqual([2, 29, 203]);
  expect(dates("sakina-birth")).toEqual([[7, 20, 47]]);
  expect(dates("abu-talib-death")).toEqual([[7, 26, -4]]);
  expect(data.people.find((p) => p.id === "abu-talib")?.death.dates.map((d) => d.year)).toEqual([
    4, 3,
  ]);
  expect(dates("zaynab-birth")).toEqual([[5, 5, 5]]);
  expect(dates("hasan-death")).toEqual([
    [2, 7, 50],
    [2, 28, 50],
  ]);
  expect(events.some((e) => e.figure_ids?.includes("abu-bakr"))).toBe(false);
  expect(data.people.some((p) => p.id === "abu-bakr")).toBe(false);
  const standalone = calendarEvents([]);
  expect(standalone.every((e) => !/^(Birth|Death|Martyrdom) of /.test(e.title.en!))).toBe(true);
  expect(standalone.some((e) => e.id === "prophet-khadija-marriage")).toBe(true);
  const ids = new Set(data.people.map((p) => p.id));
  for (const event of events) {
    expect(event.figure_ids?.every((id) => ids.has(id)) ?? true).toBe(true);
    expect(Object.keys(event.title).length).toBe(15);
  }
});

test("only complete Hijri claims from verified figures create anniversaries", () => {
  const person = {
    id: "test",
    verified: true,
    display_names: { en: "Test" },
    gender: "male",
    birth: { dates: [] },
    death: {
      dates: [
        { year: 1, era: "AH", status: "accepted" },
        { year: 1, month: 2, day: 3, era: "CE", status: "accepted" },
        { year: 1, month: 1, day: 10, era: "AH", status: "accepted" },
      ],
    },
  };
  expect(calendarEvents([person]).filter((e) => e.figure_ids?.includes(person.id))).toHaveLength(1);
  expect(calendarEvents([{ ...person, verified: false }])).toEqual(calendarEvents([]));
});
