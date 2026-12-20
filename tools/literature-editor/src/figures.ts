// Edit names, life events, and browser groups here. Family links and sources stay in figures.json.
import type { CalendarPerson } from "../../../shared/scripts/events.ts";
import { Ajv2020 } from "ajv/dist/2020.js";
import schema from "../../../shared/figures/schema.json";
import { schemaError } from "./poem.ts";

const matchesSchema = new Ajv2020({ allErrors: false })
  .addFormat("uri", (s: string) => URL.canParse(s))
  .compile(schema);

export const figureID = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

export type FigurePerson = CalendarPerson & { [key: string]: unknown };
export type FigureGroup = { id: string; figure_ids: string[]; [key: string]: unknown };
export type FiguresFile = {
  people: FigurePerson[];
  browser_groups: FigureGroup[];
  [key: string]: unknown;
};
export type FigureEdit = { person: FigurePerson; group: string; isNew: boolean };

/** Throws the first problem with the edit; otherwise returns the file with it applied. */
export function upsertFigure(data: FiguresFile, edit: FigureEdit): FiguresFile {
  const { person, group, isNew } = edit;
  const check = (ok: unknown, message: string) => {
    if (!ok) throw Error(message);
  };
  check(
    typeof person?.id === "string" && figureID.test(person.id),
    "Use lowercase letters, digits and hyphens for the ID.",
  );
  const next = structuredClone(data);
  const index = next.people.findIndex((p) => p.id === person.id);
  check(!isNew || index < 0, "There is already a figure with the ID " + person.id + ".");
  check(isNew || index >= 0, "No figure with the ID " + person.id + ".");
  const target = next.browser_groups.find((g) => g.id === group);
  check(target, "Choose a browser group.");
  const saved = structuredClone(person);
  if (saved.verified !== true) delete saved.verified;
  if (index < 0) next.people.push(saved);
  else next.people[index] = saved;
  for (const g of next.browser_groups)
    if (g !== target) g.figure_ids = g.figure_ids.filter((id) => id !== person.id);
  if (!target!.figure_ids.includes(person.id)) target!.figure_ids.push(person.id);
  if (!matchesSchema(next)) throw Error(schemaError(matchesSchema.errors));
  return next;
}

export const formatFigures = (data: FiguresFile) => JSON.stringify(data, null, 2) + "\n";
