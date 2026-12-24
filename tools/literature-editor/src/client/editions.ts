import { app, edition, choices, aliases } from "./state.ts";
import { searchNames } from "./figures.ts";
import { input, category, authors, reciters, description, el, k, details } from "./dom.ts";
import { formatReciters, newEdition } from "../poem.ts";
import { editionKey } from "./keys.ts";
import { closeComposer } from "./notes.ts";
import { makeState, ensureAnchor } from "./view.ts";
import { renderRail, refreshStatus, status } from "./status.ts";
import { save } from "./files.ts";
import { renderSubjects } from "./subjects.ts";

export const credits = [
  ["lang", "language"],
  ["source", "source"],
  ["translator", "translator"],
] as const;

export function editionName(i: number) {
  return (i ? "Translation" : "Original") + " · " + app.poem.editions[i]!.language;
}

export function metadata() {
  input("title").value = app.poem.title;
  category.value = app.poem.category;
  authors.value = app.poem.authors.join("\n");
  // Don't reformat the reciters while they're being typed.
  if (document.activeElement !== reciters) reciters.value = formatReciters(app.poem.reciters);
  for (const [id, key] of credits) input(id).value = edition()[key];
  description.value = edition().description ?? "";
  el("translatorLabel").hidden = !app.index;
  el("editionName").textContent = editionName(app.index) + " · changes with the tab";
  el("detailsHint").textContent = k("Mod-.") + " or Esc to close";
  el("tabs").replaceChildren(
    ...app.poem.editions.map((_, i) => {
      const b = document.createElement("button");
      b.setAttribute("role", "tab");
      b.setAttribute("aria-selected", String(i === app.index));
      b.tabIndex = -1;
      b.innerHTML = "<span></span><kbd></kbd>";
      b.querySelector("span")!.textContent = editionName(i);
      b.querySelector("kbd")!.textContent = i < 9 ? k(editionKey(i + 1)) : "";
      b.onmousedown = (ev) => ev.preventDefault();
      b.onclick = () => switchEdition(i);
      return b;
    }),
  );
  choices.clear();
  for (const p of app.poem.people) if (!p.figureID && p.name) choices.set(p.name, p);
  aliases.clear();
  for (const f of app.figures) {
    const name = f.display_names.ar ?? f.display_names.en ?? f.id;
    aliases.set(name, searchNames(f));
    choices.set(
      name,
      app.poem.people.find((p) => p.figureID === f.id) ?? { id: f.id, figureID: f.id },
    );
  }
  renderSubjects();
}

export function personName(id?: string) {
  const person = app.poem.people.find((p) => p.id === id);
  if (!person) return;
  if (person.name) return person.name;
  const f = app.figures.find((f) => f.id === person.figureID);
  return f?.display_names.ar ?? f?.display_names.en ?? person.figureID;
}

export function switchEdition(i: number) {
  if (i === app.index || !app.poem.editions[i]) return;
  closeComposer(false);
  app.moving = false;
  app.states.set(edition(), app.view.state);
  app.index = i;
  app.focusedNote = undefined;
  app.view.setState(app.states.get(edition()) ?? makeState());
  metadata();
  ensureAnchor();
  renderRail();
  refreshStatus();
  app.view.focus();
  save();
}

export function addEdition(language: string) {
  let tag: string;
  try {
    tag = Intl.getCanonicalLocales(language)[0]!;
  } catch {
    return status("“" + language + "” isn't a language tag. Try en, fa or ur.");
  }
  if (app.poem.editions.some((e) => e.language === tag))
    return status("There is already a " + tag + " edition.");
  app.poem.editions.push(newEdition(tag));
  switchEdition(app.poem.editions.length - 1);
  status("Translation added. Type or paste the " + tag + " text.");
}

export function removeEdition() {
  if (!app.index) return;
  const removed = app.index;
  switchEdition(0);
  app.states.delete(app.poem.editions[removed]!);
  app.poem.editions.splice(removed, 1);
  app.pending = Object.fromEntries(
    Object.entries(app.pending)
      .filter(([i]) => +i !== removed)
      .map(([i, p]) => [+i > removed ? +i - 1 : +i, p]),
  );
  metadata();
  save();
  status("Translation removed.");
}

export function toggleDetails(show = details.hidden) {
  details.hidden = !show;
  if (!show) return app.view.focus();
  // Start where there's something left to fill in.
  const fields = [description, authors, reciters, input("source")];
  (fields.find((f) => !f.value.trim()) ?? description).focus();
}
