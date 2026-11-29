import { type Command, editionKey } from "./keys.ts";
import { commands } from "./commands.ts";
import { cheatsheet, k } from "./dom.ts";

export function showCheatsheet() {
  const groups = new Map<string, Command[]>();
  const seen = new Set<string>();
  for (const c of commands()) {
    if (!c.keys?.length) continue;
    const id = c.id.replace(/\.(general|meaning|person)$/, "");
    if (seen.has(id + c.keys[0])) continue;
    seen.add(id + c.keys[0]);
    groups.set(c.group, [...(groups.get(c.group) ?? []), c]);
  }
  const extra: [string, string, string][] = [
    ["Note", "Alt-1", "General note on the selection or word"],
    ["Note", "Alt-2", "Word meaning (Gemini suggests one)"],
    ["Note", "Alt-3", "Person or Figure (Gemini suggests who)"],
    ["Note", "Alt-1 … Alt-3", "In a note: switch its kind"],
    ["Edition", editionKey(1) + " … " + editionKey(9), "Switch edition"],
  ];
  const body = cheatsheet.querySelector(".sheet")!;
  body.replaceChildren(
    ...[...groups].map(([group, list]) => {
      const section = document.createElement("section");
      const h = document.createElement("h3");
      h.textContent = group;
      const dl = document.createElement("dl");
      const rows: [string, string][] = list
        .filter(
          (c) =>
            !(
              c.id.startsWith("note.kind.") ||
              c.id.startsWith("note.add.") ||
              c.id.startsWith("edition.")
            ),
        )
        .map((c) => [c.keys!.map(k).join("  "), sheetLabel(c)]);
      for (const [g, keys, text] of extra)
        if (g === group) rows.push([keys.split(" … ").map(k).join(" … "), text]);
      for (const [keys, text] of rows) {
        const dt = document.createElement("dt");
        dt.append(
          ...keys
            .split("  ")
            .map((s) => Object.assign(document.createElement("kbd"), { textContent: s })),
        );
        const dd = document.createElement("dd");
        dd.textContent = text;
        dl.append(dt, dd);
      }
      section.append(h, dl);
      return section;
    }),
  );
  cheatsheet.showModal();
}

export function sheetLabel(c: Command) {
  const labels: Record<string, string> = {
    "note.primary": "Add a note, or edit the note under the caret",
    "note.save": "Save note (while writing)",
    "note.close": "Close note, keep unsaved text",
    "note.suggest": "Suggest a word meaning or person with Gemini",
    "note.move": "Move a note to another phrase",
    "note.remove": "Remove or discard a note",
    "doc.details": "Description, authors, reciters and credits",
    "focus.poem": "Back to the poem",
  };
  return labels[c.id] ?? c.label;
}
