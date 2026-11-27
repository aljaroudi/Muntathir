import { app, range, type DocumentFile, edition, choices, draft } from "./state.ts";
import { fileName } from "../poem.ts";
import { validate } from "../poem.ts";
import { EditorView } from "@codemirror/view";
import { el, k } from "./dom.ts";
import { makeState, ensureAnchor } from "./view.ts";
import { metadata } from "./editions.ts";
import { renderRail, refreshStatus, status } from "./status.ts";
import { openComposer } from "./notes.ts";
import { palette, commands } from "./commands.ts";
import { renderLibrary } from "./library.ts";

export const storage = "literature-editor-draft-v1";

export const previousStorage = "literature-editor-previous-v1";

export function snapshot() {
  return {
    poem: app.poem,
    cursor: {
      editionIndex: app.index,
      selection: [range().anchor, range().head],
      pending: app.pending,
    },
    source: app.source,
    baseline: app.baseline,
  };
}

export function save() {
  try {
    localStorage.setItem(storage, JSON.stringify(snapshot()));
    app.saved = true;
  } catch {
    app.saved = false;
  }
}

export function load(file: DocumentFile) {
  const next = validate("poem" in file ? file.poem : file, false);
  const c = ("cursor" in file && file.cursor) || {};
  app.view?.destroy();
  app.poem = next;
  app.source = ("source" in file && file.source) || undefined;
  app.baseline =
    ("baseline" in file && file.baseline) || (app.source ? JSON.stringify(app.poem) : "");
  app.states = new Map();
  app.index = c.editionIndex && app.poem.editions[c.editionIndex] ? c.editionIndex : 0;
  app.pending = c.pending ?? {};
  app.moving = false;
  app.focusedNote = undefined;
  app.view = new EditorView({ parent: el("editor"), state: makeState() });
  const legacy = Number.isInteger(c.runIndex);
  const offset = legacy
    ? edition()
        .runs.slice(0, c.runIndex)
        .reduce((n, r) => n + r.text.length, 0)
    : 0;
  const clamp = (n = 0) => Math.min(app.view.state.doc.length, Math.max(0, offset + n));
  const [anchorPos, head] = [clamp(c.selection?.[0]), clamp(c.selection?.[1])];
  if (legacy && (c.editing || c.body || c.person))
    app.pending[app.index] = {
      from: Math.min(anchorPos, head),
      to: Math.max(anchorPos, head),
      id: c.editing,
      kind: c.kind ?? "general",
      body: c.body ?? "",
      person: c.person ?? "",
      dirty: true,
    };
  app.view.dispatch({ selection: { anchor: anchorPos, head } });
  metadata();
  // Older drafts named Figures as "ar / en · id"; the picker now shows the Arabic name alone.
  for (const p of Object.values(app.pending)) {
    if (!p.person.includes(" · ")) continue;
    const previousID = p.person.split(" · ").at(-1);
    const found = [...choices].find(([, person]) => person.id === previousID)?.[0];
    if (found) p.person = found;
  }
  for (const [i, p] of Object.entries(app.pending)) if (!p.dirty) delete app.pending[+i];
  ensureAnchor();
  renderRail();
  refreshStatus();
  if (draft() && (c.openPanel || legacy)) openComposer();
  if ("cursor" in file) save();
}

export const fileLabel = () => (app.source ? app.source + ".poem.json" : "New poem");

export const empty = () =>
  !app.poem.title.trim() && app.poem.editions.every((e) => e.runs.every((r) => !r.text.trim()));

/** A shared poem with edits, or a new poem with any text in it. */
export const unsaved = () => (app.source ? JSON.stringify(app.poem) !== app.baseline : !empty());

export function replace(file: DocumentFile, message: string) {
  try {
    localStorage.setItem(previousStorage, JSON.stringify(snapshot()));
  } catch {}
  try {
    load(file);
  } catch (e) {
    return status(e instanceof Error ? e.message : String(e));
  }
  save();
  app.view.focus();
  status(message);
}

export function restorePrevious() {
  const previous = localStorage.getItem(previousStorage);
  if (!previous) return;
  replace(JSON.parse(previous), "Previous poem restored.");
}

export async function refreshLibrary() {
  try {
    app.library = await (await fetch("/api/poems")).json();
    renderLibrary();
  } catch {
    status("Couldn't list shared/literature. Is the editor server running?");
  }
}

export async function openPoem(id: string, message = "Opened " + id + ".poem.json") {
  try {
    const response = await fetch("/api/poems/" + id);
    if (!response.ok) throw Error((await response.json()).error);
    const disk = await response.json();
    replace({ poem: disk, source: id, baseline: JSON.stringify(disk) }, message);
  } catch (e) {
    status(e instanceof Error ? e.message : String(e));
  }
}

/** ⌘S writes the poem into shared/literature, where the apps bundle it. */
export async function saveFile(name?: string) {
  const id = name ?? app.source;
  if (!id) return palette.start(commands().find((c) => c.id === "file.saveAs")!);
  if (!fileName.test(id))
    return status("Use lowercase letters, digits and hyphens, for example madaris-ayat.");
  if (id !== app.source && app.library.some((p) => p.id === id))
    return status(
      id + ".poem.json already exists. Open it with " + k("Mod-p") + " or pick another name.",
    );
  try {
    if (Object.values(app.pending).some((p) => p.dirty))
      throw Error("Save or discard the unfinished note first.");
    const candidate = { ...app.poem, id };
    validate(candidate, true, app.verified);
    const response = await fetch("/api/poems/" + id, {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(candidate),
    });
    const result = await response.json();
    if (!response.ok) throw Error(result.error);
    app.poem.id = id;
    app.source = id;
    app.baseline = JSON.stringify(app.poem);
    save();
    await refreshLibrary();
    refreshStatus();
    status("Saved " + result.saved);
  } catch (e) {
    status(e instanceof Error ? e.message : String(e));
  }
}

export function download(finished: boolean) {
  try {
    if (finished && Object.values(app.pending).some((p) => p.dirty))
      throw Error("Save or discard the unfinished note before exporting.");
    validate(app.poem, finished, app.verified);
    const link = document.createElement("a");
    link.href = URL.createObjectURL(
      new Blob([JSON.stringify(finished ? app.poem : snapshot(), null, 2) + "\n"], {
        type: "application/json",
      }),
    );
    link.download = (app.poem.id || "poem") + (finished ? ".poem.json" : ".draft.json");
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 1000);
    status(finished ? "Poem file downloaded." : "Draft downloaded.");
  } catch (e) {
    status(e instanceof Error ? e.message : String(e));
  }
}
