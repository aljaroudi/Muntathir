import { draft, app, all, edition, choices, aliases } from "./state.ts";
import { ordered } from "./document.ts";
import { composerUI } from "./composer.ts";
import { save } from "./files.ts";
import { status } from "./status.ts";
import { k } from "./dom.ts";
import { separator } from "./combobox.ts";

export let suggesting = 0;

/** Fills an empty word-meaning note with a suggestion. `again` replaces what's there. */
export async function suggestMeaning(again = false) {
  const p = draft();
  if (!p || p.kind !== "meaning" || (!again && p.body.trim())) return;
  const doc = app.view.state.doc;
  const first = Math.max(1, doc.lineAt(p.from).number - 1);
  const last = Math.min(doc.lines, doc.lineAt(p.to).number + 1);
  const context = doc.sliceString(doc.line(first).from, doc.line(last).to);
  const examples = ordered(all())
    .filter((m) => m.note.kind === "meaning" && m.id !== p.id)
    .sort((a, b) => Math.abs(a.from - p.from) - Math.abs(b.from - p.from))
    .slice(0, 8)
    .map((m) => ({ phrase: app.view.state.sliceDoc(m.from, m.to), body: m.note.body }));
  const request = ++suggesting;
  const before = p.body;
  composerUI()?.busy(true);
  try {
    const response = await fetch("/api/define", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        title: app.poem.title,
        authors: app.poem.authors,
        language: edition().language,
        phrase: app.view.state.sliceDoc(p.from, p.to),
        context,
        examples,
      }),
    });
    const result = await response.json();
    if (!response.ok) throw Error(result.error);
    // Drop it if the note changed hands or you started typing meanwhile.
    if (request !== suggesting || draft() !== p || p.body !== before || p.kind !== "meaning")
      return;
    Object.assign(p, { body: result.body, dirty: true });
    composerUI()?.sync(true);
    composerUI()?.focus("body");
    save();
    status("Suggested by Gemini. Review it, then " + k("Mod-Enter") + " to save.");
  } catch (e) {
    if (request === suggesting)
      status("No suggestion: " + (e instanceof Error ? e.message : String(e)));
  } finally {
    if (request === suggesting) composerUI()?.busy(false);
  }
}

/** Fills an empty person note with the name Gemini picks from the choices. */
export async function suggestPerson(again = false) {
  const p = draft();
  if (!p || p.kind !== "person" || (!again && p.person.trim()) || !choices.size) return;
  const before = p.person;
  const doc = app.view.state.doc;
  const first = Math.max(1, doc.lineAt(p.from).number - 1);
  const last = Math.min(doc.lines, doc.lineAt(p.to).number + 1);
  const request = ++suggesting;
  composerUI()?.busy(true);
  try {
    const response = await fetch("/api/identify", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        title: app.poem.title,
        authors: app.poem.authors,
        phrase: app.view.state.sliceDoc(p.from, p.to),
        context: doc.sliceString(doc.line(first).from, doc.line(last).to),
        choices: [...choices.keys()].map((name) => ({ name, aliases: aliases.get(name) ?? [] })),
      }),
    });
    const result = await response.json();
    if (!response.ok) throw Error(result.error);
    if (request !== suggesting || draft() !== p || p.person !== before || p.kind !== "person")
      return;
    if (!result.names.length) return status("Gemini found no matching person. Type a name.");
    Object.assign(p, { person: result.names.join(separator), dirty: true });
    composerUI()?.sync(true);
    composerUI()?.focus("person");
    save();
    status("Suggested by Gemini. " + k("Mod-Enter") + " to save, or type another name.");
  } catch (e) {
    if (request === suggesting)
      status("No suggestion: " + (e instanceof Error ? e.message : String(e)));
  } finally {
    if (request === suggesting) composerUI()?.busy(false);
  }
}
