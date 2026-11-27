import type { LibraryPoem } from "./state.ts";

const compare = (a: string, b: string) =>
  a.localeCompare(b, undefined, { numeric: true, sensitivity: "base" });

/** The authors as one credit, joined the way the locale lists names, as the apps show it. */
export const byline = (authors: string[], locale?: string) =>
  new Intl.ListFormat(locale, { type: "conjunction" }).format(authors);

/** Poems sectioned by byline, sorted by name, titles sorted within: the apps' Literature list. */
export function byAuthor(poems: LibraryPoem[], locale?: string) {
  const groups = new Map<string, LibraryPoem[]>();
  for (const p of [...poems].sort((a, b) => compare(a.title, b.title))) {
    const key = byline(p.authors ?? [], locale);
    groups.set(key, [...(groups.get(key) ?? []), p]);
  }
  return [...groups].sort(([a], [b]) => compare(a, b));
}
