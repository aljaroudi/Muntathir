import type { Figure } from "./state.ts";

/** Every name a Figure can be searched by: display names, laqabs, kunyas and the rest. */
export function searchNames(f: Figure) {
  return [
    ...Object.values(f.display_names),
    ...Object.values(f.names ?? {}).flatMap((byKind) => Object.values(byKind).flat()),
  ];
}

// A bare first name or a nickname is too loose to link someone without picking them.
const loose = new Set(["name", "nickname"]);

/** Figures that typed text names outright. Titles shared by several Figures return them all. */
export function matchFigures(figures: Figure[], value: string) {
  return figures.filter(
    (f) =>
      f.id === value ||
      Object.values(f.display_names).includes(value) ||
      Object.values(f.names ?? {}).some((byKind) =>
        Object.entries(byKind).some(
          ([kind, names]) => !loose.has(kind) && [names].flat().includes(value),
        ),
      ),
  );
}

export function needsReview(person: Figure) {
  return (["birth", "death"] as const).some((key) =>
    person[key]?.dates.some((date) => date.status !== "accepted" || !date.citations?.length),
  );
}
