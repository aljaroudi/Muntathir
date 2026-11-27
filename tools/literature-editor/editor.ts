import { Compartment, Prec, Transaction } from "@codemirror/state";
import { EditorView, Decoration, drawSelection, keymap, placeholder } from "@codemirror/view";
import { defaultKeymap, historyKeymap, isolateHistory, undo, redo } from "@codemirror/commands";
import {
  documentState,
  serialize,
  marks,
  setMarks,
  conflict,
  activeMark,
  ordered,
  type Mark,
  type Note,
  type Edition,
} from "./document.ts";
import { kinds, newEdition, newPoem, validate } from "./poem.js";
import {
  anchor,
  setAnchor,
  composerExtension,
  composerUI,
  setKind,
  kindOrder,
  type Draft,
} from "./composer.ts";
import { createPalette } from "./palette.ts";
import { createRail } from "./rail.ts";
import { editionKey, label, matches, type Command, type Scope } from "./keys.ts";

type Person = { id: string; name?: string; figureID?: string };
type Poem = {
  id: string;
  people: Person[];
  editions: Edition[];
  title: string;
  authors: string[];
};
type Cursor = Partial<Draft> & {
  editionIndex?: number;
  selection?: number[];
  runIndex?: number;
  editing?: string;
  openPanel?: boolean;
  pending?: Record<number, Draft>;
};
type DocumentFile =
  | Poem
  | { poem: Poem; cursor?: Cursor; source?: string; baseline?: string };
type LibraryPoem = { id: string; title: string };
type Figure = { id: string; verified: boolean; display_names: Record<string, string> };

const credits = [
  ["lang", "language"],
  ["source", "source"],
  ["translator", "translator"],
] as const;
const el = (id: string) => document.getElementById(id)!;
const input = (id: string) => el(id) as HTMLInputElement;
const authors = el("authors") as HTMLTextAreaElement;
const details = el("details");
const cheatsheet = el("cheatsheet") as HTMLDialogElement;
const storage = "literature-editor-draft-v1";
const previousStorage = "literature-editor-previous-v1";
const k = (key: string) => label(key);
const fileName = /^[a-z0-9]+(-[a-z0-9]+)*$/;

let figures: Figure[] = [];
try {
  const response = await fetch("/figures.json");
  figures = (await response.json()).people.filter((p: Figure) => p.verified);
} catch {
  queueMicrotask(() => status("Figures unavailable. You can still write and save a draft."));
}
const verified = new Set(figures.map((p) => p.id));
const choices = new Map<string, Person>();

let poem: Poem,
  index: number,
  view: EditorView,
  pending: Record<number, Draft>,
  moving: boolean,
  focusedNote: string | undefined,
  saved = true,
  /** The shared/literature file this poem came from, if any. */
  source: string | undefined,
  /** The poem as last opened or saved, to tell whether it has unsaved changes. */
  baseline = "",
  library: LibraryPoem[] = [];
let states: Map<Edition, EditorView["state"]>;
const edition = () => poem.editions[index];
const all = () => view.state.field(marks);
const range = () => view.state.selection.main;
const draft = () => pending[index] as Draft | undefined;
const composerOpen = () => Boolean(view.state.field(anchor)?.open);
const active = () => activeMark(all(), range().from, range().to, focusedNote);
const direction = new Compartment();

// ---------- Editor state ----------

function rtl(lang: string) {
  try {
    return ["Arab", "Hebr", "Syrc", "Thaa", "Nkoo", "Adlm"].includes(
      new Intl.Locale(lang).maximize().script ?? "",
    );
  } catch {
    return /^(ar|fa|he|ur)(-|$)/i.test(lang);
  }
}
function attributes() {
  const lang = edition().language;
  return EditorView.contentAttributes.of({
    dir: rtl(lang) ? "rtl" : "ltr",
    lang,
    "aria-label": "Poem text",
  });
}
const decorations = EditorView.decorations.compute([marks, anchor, "selection"], (state) => {
  const seen = new Set<string>();
  const sel = state.selection.main;
  const current = activeMark(state.field(marks), sel.from, sel.to);
  const ranges = state.field(marks).flatMap((m) => {
    const key = m.from + ":" + m.to;
    if (m.from === m.to || seen.has(key)) return [];
    seen.add(key);
    const on = current && current.from === m.from && current.to === m.to;
    return [
      Decoration.mark({
        class: "mark " + noteClass(m.note) + (on ? " active" : ""),
        attributes: { "data-note": m.id },
      }).range(m.from, m.to),
    ];
  });
  const a = state.field(anchor);
  if (a && a.from < a.to) ranges.push(Decoration.mark({ class: "draft" }).range(a.from, a.to));
  return Decoration.set(ranges, true);
});

const husayn = "husayn-ibn-ali";
/** Notes about Imam al-Husayn read in red, as in the apps. */
function noteClass(note: Note) {
  const person = note.personID && poem.people.find((p) => p.id === note.personID);
  return note.kind + (person && person.figureID === husayn ? " husayn" : "");
}
function makeState() {
  return documentState(edition(), [
    direction.of(attributes()),
    decorations,
    EditorView.lineWrapping,
    drawSelection(),
    placeholder("Type or paste the poem. Select words and press " + k("Mod-Enter") + " to add a note."),
    Prec.highest(
      EditorView.domEventHandlers({
        keydown: (e) => dispatch(e, "editor"),
      }),
    ),
    keymap.of([...historyKeymap, ...defaultKeymap]),
    composerExtension({
      draft,
      people: () => [...choices.keys()],
      changed() {
        save();
        refreshStatus();
      },
      keydown: (e) => dispatch(e, "composer"),
    }),
    EditorView.domEventHandlers({
      click(event) {
        const id = (event.target as Element).closest<HTMLElement>("[data-note]")?.dataset.note;
        if (id && range().empty && !moving) inspect(id);
      },
    }),
    EditorView.updateListener.of((update) => {
      const marksChanged = update.startState.field(marks) !== update.state.field(marks);
      const a = update.state.field(anchor);
      // Only edits move the draft's phrase; a newly opened note sets its own anchor.
      if (a && draft() && update.docChanged) Object.assign(draft()!, { from: a.from, to: a.to });
      if (update.docChanged || marksChanged)
        Object.assign(edition(), serialize(update.state, Object.keys(edition().notes)));
      if (update.docChanged || marksChanged || update.selectionSet) save();
      if (marksChanged || update.docChanged) renderRail();
      if (update.selectionSet && !update.docChanged) {
        const a = active();
        if (a?.id !== focusedNote && !(a && focusedNote && sameRange(a.id, focusedNote)))
          focusedNote = undefined;
      }
      refreshStatus();
    }),
  ]);
}
function sameRange(a: string, b: string) {
  const ma = all().find((m) => m.id === a);
  const mb = all().find((m) => m.id === b);
  return ma && mb && ma.from === mb.from && ma.to === mb.to;
}
function ensureAnchor() {
  const p = draft();
  if (p && !view.state.field(anchor))
    view.dispatch({ effects: setAnchor.of({ from: p.from, to: p.to, open: false }) });
}

// ---------- Persistence ----------

function snapshot() {
  return {
    poem,
    cursor: { editionIndex: index, selection: [range().anchor, range().head], pending },
    source,
    baseline,
  };
}
function save() {
  try {
    localStorage.setItem(storage, JSON.stringify(snapshot()));
    saved = true;
  } catch {
    saved = false;
  }
}
function load(file: DocumentFile) {
  const next = validate("poem" in file ? file.poem : file, false);
  const c = ("cursor" in file && file.cursor) || {};
  view?.destroy();
  poem = next;
  source = ("source" in file && file.source) || undefined;
  baseline = ("baseline" in file && file.baseline) || (source ? JSON.stringify(poem) : "");
  states = new Map();
  index = c.editionIndex && poem.editions[c.editionIndex] ? c.editionIndex : 0;
  pending = c.pending ?? {};
  moving = false;
  focusedNote = undefined;
  view = new EditorView({ parent: el("editor"), state: makeState() });
  const legacy = Number.isInteger(c.runIndex);
  const offset = legacy
    ? edition()
        .runs.slice(0, c.runIndex)
        .reduce((n, r) => n + r.text.length, 0)
    : 0;
  const [anchorPos, head] = (c.selection ?? [0, 0]).map((n) =>
    Math.min(view.state.doc.length, Math.max(0, offset + n)),
  );
  if (legacy && (c.editing || c.body || c.person))
    pending[index] = {
      from: Math.min(anchorPos, head),
      to: Math.max(anchorPos, head),
      id: c.editing,
      kind: c.kind ?? "general",
      body: c.body ?? "",
      person: c.person ?? "",
      dirty: true,
    };
  view.dispatch({ selection: { anchor: anchorPos, head } });
  metadata();
  if (legacy && pending[index]?.person.includes(" · ")) {
    const previousID = pending[index].person.split(" · ").at(-1);
    const found = [...choices].find(([, person]) => person.id === previousID)?.[0];
    if (found) pending[index].person = found;
  }
  for (const [i, p] of Object.entries(pending)) if (!p.dirty) delete pending[+i];
  ensureAnchor();
  renderRail();
  refreshStatus();
  if (draft() && (c.openPanel || legacy)) openComposer();
  if ("cursor" in file) save();
}
const fileLabel = () => (source ? source + ".poem.json" : "New poem");
const empty = () =>
  !poem.title.trim() && poem.editions.every((e) => e.runs.every((r) => !r.text.trim()));
/** A shared poem with edits, or a new poem with any text in it. */
const unsaved = () => (source ? JSON.stringify(poem) !== baseline : !empty());
function replace(file: DocumentFile, message: string) {
  try {
    localStorage.setItem(previousStorage, JSON.stringify(snapshot()));
  } catch {}
  try {
    load(file);
  } catch (e) {
    return status(e instanceof Error ? e.message : String(e));
  }
  save();
  view.focus();
  status(message);
}
function restorePrevious() {
  const previous = localStorage.getItem(previousStorage);
  if (!previous) return;
  replace(JSON.parse(previous), "Previous poem restored.");
}
async function refreshLibrary() {
  try {
    library = await (await fetch("/api/poems")).json();
  } catch {
    status("Couldn't list shared/literature. Is the editor server running?");
  }
}
async function openPoem(id: string, message = "Opened " + id + ".poem.json") {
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
async function saveFile(name?: string) {
  const id = name ?? source;
  if (!id) return palette.start(commands().find((c) => c.id === "file.saveAs")!);
  if (!fileName.test(id))
    return status("Use lowercase letters, digits and hyphens, for example madaris-ayat.");
  if (id !== source && library.some((p) => p.id === id))
    return status(id + ".poem.json already exists. Open it with " + k("Mod-p") + " or pick another name.");
  try {
    if (Object.values(pending).some((p) => p.dirty))
      throw Error("Save or discard the unfinished note first.");
    const candidate = { ...poem, id };
    validate(candidate, true, verified);
    const response = await fetch("/api/poems/" + id, {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(candidate),
    });
    const result = await response.json();
    if (!response.ok) throw Error(result.error);
    poem.id = id;
    source = id;
    baseline = JSON.stringify(poem);
    save();
    await refreshLibrary();
    refreshStatus();
    status("Saved " + result.saved);
  } catch (e) {
    status(e instanceof Error ? e.message : String(e));
  }
}
function download(finished: boolean) {
  try {
    if (finished && Object.values(pending).some((p) => p.dirty))
      throw Error("Save or discard the unfinished note before exporting.");
    validate(poem, finished, verified);
    const link = document.createElement("a");
    link.href = URL.createObjectURL(
      new Blob([JSON.stringify(finished ? poem : snapshot(), null, 2) + "\n"], {
        type: "application/json",
      }),
    );
    link.download = (poem.id || "poem") + (finished ? ".poem.json" : ".draft.json");
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 1000);
    status(finished ? "Poem file downloaded." : "Draft downloaded.");
  } catch (e) {
    status(e instanceof Error ? e.message : String(e));
  }
}

// ---------- Metadata, editions, details ----------

function editionName(i: number) {
  return (i ? "Translation" : "Original") + " · " + poem.editions[i].language;
}
function metadata() {
  input("title").value = poem.title;
  authors.value = poem.authors.join("\n");
  for (const [id, key] of credits) input(id).value = edition()[key];
  el("translatorLabel").hidden = !index;
  el("tabs").replaceChildren(
    ...poem.editions.map((e, i) => {
      const b = document.createElement("button");
      b.setAttribute("role", "tab");
      b.setAttribute("aria-selected", String(i === index));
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
  for (const p of poem.people) if (!p.figureID && p.name) choices.set(p.name, p);
  for (const f of figures) {
    const names = [...new Set([f.display_names.ar, f.display_names.en].filter(Boolean))];
    choices.set(
      names.join(" / ") + " · " + f.id,
      poem.people.find((p) => p.figureID === f.id) ?? { id: f.id, figureID: f.id },
    );
  }
}
function personName(id?: string) {
  const person = poem.people.find((p) => p.id === id);
  if (!person) return;
  if (person.name) return person.name;
  const f = figures.find((f) => f.id === person.figureID);
  return f?.display_names.ar ?? f?.display_names.en ?? person.figureID;
}
function switchEdition(i: number) {
  if (i === index || !poem.editions[i]) return;
  closeComposer(false);
  moving = false;
  states.set(edition(), view.state);
  index = i;
  focusedNote = undefined;
  view.setState(states.get(edition()) ?? makeState());
  metadata();
  ensureAnchor();
  renderRail();
  refreshStatus();
  view.focus();
  save();
}
function addEdition(language: string) {
  let tag: string;
  try {
    [tag] = Intl.getCanonicalLocales(language);
  } catch {
    return status("“" + language + "” isn't a language tag. Try en, fa or ur.");
  }
  if (poem.editions.some((e) => e.language === tag))
    return status("There is already a " + tag + " edition.");
  poem.editions.push(newEdition(tag));
  switchEdition(poem.editions.length - 1);
  status("Translation added. Type or paste the " + tag + " text.");
}
function removeEdition() {
  if (!index) return;
  const removed = index;
  switchEdition(0);
  states.delete(poem.editions[removed]);
  poem.editions.splice(removed, 1);
  pending = Object.fromEntries(
    Object.entries(pending)
      .filter(([i]) => +i !== removed)
      .map(([i, p]) => [+i > removed ? +i - 1 : +i, p]),
  );
  metadata();
  save();
  status("Translation removed.");
}
function toggleDetails(show = details.hidden) {
  details.hidden = !show;
  if (show) authors.focus();
  else view.focus();
}

// ---------- Notes ----------

function select(from: number, to = from) {
  view.dispatch({ selection: { anchor: from, head: to }, scrollIntoView: true });
  view.focus();
}
function overlap() {
  return conflict(all(), range().from, range().to, moving ? draft()?.id : undefined);
}
function openComposer() {
  const p = draft();
  if (!p) return;
  view.dispatch({
    effects: setAnchor.of({ from: p.from, to: p.to, open: true }),
    scrollIntoView: true,
  });
  composerUI()?.sync();
  composerUI()?.focus();
  refreshStatus();
}
/** Esc: a clean draft disappears, an edited one stays as a dashed phrase. */
function closeComposer(focus = true) {
  const p = draft();
  if (p && !p.dirty) delete pending[index];
  const next = draft();
  // Collapse the phrase selection so the next keystroke doesn't overwrite it.
  const r = range();
  view.dispatch({
    effects: setAnchor.of(next ? { from: next.from, to: next.to, open: false } : null),
    ...(focus && !r.empty ? { selection: { anchor: r.to } } : {}),
  });
  if (focus) view.focus();
  save();
  refreshStatus();
}
function inspect(id: string) {
  const m = all().find((m) => m.id === id);
  if (!m) return;
  focusedNote = id;
  const p = draft();
  if (p?.dirty && p.id !== id) {
    select(m.from, m.to);
    return status("You have an unsaved note. " + k("Mod-Enter") + " on it to finish, or discard it.");
  }
  if (p?.id !== id) {
    const person = poem.people.find((p) => p.id === m.note.personID);
    const found = [...choices].find(([, p]) => p.id === person?.id)?.[0];
    pending[index] = {
      from: m.from,
      to: m.to,
      id,
      kind: m.note.kind,
      body: m.note.body,
      person: found ?? person?.name ?? person?.figureID ?? "",
      dirty: false,
    };
  }
  select(m.from, m.to);
  openComposer();
  save();
}
function navigate(delta: number) {
  const list = ordered(all());
  if (!list.length) return status("This edition has no notes yet.");
  const current = list.findIndex((m) => m.id === (draft()?.id ?? active()?.id));
  const r = range();
  let next =
    current >= 0
      ? (current + delta + list.length) % list.length
      : delta > 0
        ? list.findIndex((m) => m.from >= r.to)
        : list.findLastIndex((m) => m.to <= r.from);
  if (next < 0) next = delta > 0 ? 0 : list.length - 1;
  if (draft()?.dirty && draft()!.id !== list[next].id) {
    closeComposer(false);
    focusedNote = list[next].id;
    select(list[next].from, list[next].to);
  } else inspect(list[next].id);
}
function startNote(kind: Note["kind"] = "general") {
  const { from, to } = range();
  if (!view.state.sliceDoc(from, to).trim()) return status("Select words to add a note.");
  const existing = overlap();
  if (existing) {
    select(existing.from, existing.to);
    return status("That selection crosses a note. Selected the noted phrase instead.");
  }
  if (moving) return reanchor();
  const p = draft();
  if (p?.dirty) {
    openComposer();
    return status("Finish this note first, or discard it with " + k("Mod-Shift-Backspace") + ".");
  }
  pending[index] = { from, to, kind, body: "", person: "", dirty: false };
  openComposer();
  save();
}
/** ⌘↵ in the poem does the obvious thing for where the caret is. */
function primary() {
  if (!range().empty) return startNote();
  if (moving) return status("Select the new phrase, then press " + k("Mod-Enter") + ".");
  const p = draft();
  const a = active();
  if (a && (!p?.dirty || p.id === a.id)) return inspect(a.id);
  if (p) return openComposer();
  const word = view.state.wordAt(range().head);
  if (!word) return status("Select words to add a note.");
  select(word.from, word.to);
  startNote();
}
function reanchor() {
  const p = draft();
  if (!p) return;
  const { from, to } = range();
  if (!view.state.sliceDoc(from, to).trim()) return status("Select the new phrase first.");
  if (conflict(all(), from, to, p.id)) return status("That selection crosses another note.");
  Object.assign(p, { from, to, dirty: true });
  moving = false;
  openComposer();
  save();
}
function startMove() {
  moving = true;
  view.dispatch({ effects: setAnchor.of({ from: draft()!.from, to: draft()!.to, open: false }) });
  view.focus();
  refreshStatus();
}
function changeMarks(next: Mark[], closing = true) {
  view.dispatch({
    effects: [setMarks.of(next), ...(closing ? [setAnchor.of(null)] : [])],
    annotations: [isolateHistory.of("full"), Transaction.userEvent.of("input.annotation")],
  });
}
function commit() {
  const p = draft();
  if (!p) return;
  const body = p.body.trim();
  if (!body) return status("Write the note before saving.");
  if (p.id && !all().some((m) => m.id === p.id))
    return status("This note was removed. Discard the draft or undo the removal.");
  if (!view.state.sliceDoc(p.from, p.to).trim() || conflict(all(), p.from, p.to, p.id))
    return status("The phrase is no longer valid. Move the note with " + k("Mod-Shift-Enter") + ".");
  const note: Note = { kind: p.kind, body };
  if (p.kind === "person") {
    const value = p.person.trim();
    if (!value) {
      composerUI()?.focus("person");
      return status("Choose a Figure or type a name.");
    }
    let person = choices.get(value);
    if (!person) {
      const matching = figures.filter(
        (f) => f.id === value || Object.values(f.display_names).includes(value),
      );
      if (matching.length > 1) return status("More than one Figure matches. Pick one from the list.");
      const f = matching[0];
      person = f
        ? (poem.people.find((p) => p.figureID === f.id) ?? { id: f.id, figureID: f.id })
        : { id: crypto.randomUUID(), name: value };
    }
    if (!poem.people.some((x) => x.id === person!.id)) poem.people.push(person);
    note.personID = person.id;
  }
  const mark = { from: p.from, to: p.to, id: p.id ?? crypto.randomUUID(), note };
  const next = p.id ? all().map((m) => (m.id === p.id ? mark : m)) : [...all(), mark];
  delete pending[index];
  moving = false;
  changeMarks(next);
  metadata();
  focusedNote = mark.id;
  select(mark.to);
  status(p.id ? "Note updated." : "Note added.");
}
function removeNote(target?: Mark) {
  const p = draft();
  const id = target?.id ?? p?.id;
  if (p && (!target || p.id === target.id)) delete pending[index];
  moving = false;
  if (id && all().some((m) => m.id === id)) {
    changeMarks(all().filter((m) => m.id !== id));
    status("Note removed · " + k("Mod-z") + " to undo");
  } else {
    view.dispatch({ effects: setAnchor.of(null) });
    status("Draft discarded.");
  }
  view.focus();
  save();
}
/** In the poem, ⌘⇧⌫ acts on the note under the caret, or the draft there. */
function removeHere() {
  const a = active();
  const p = draft();
  const r = range();
  if (a) return removeNote(a);
  if (p && p.from <= r.from && r.to <= p.to) return removeNote();
  status("Put the caret in a noted phrase to remove its note.");
}

// ---------- Commands ----------

function commands(): Command[] {
  const p = draft();
  const a = active();
  const r = range();
  const noNotes = () => !all().length && "No notes yet.";
  const primaryLabel = !r.empty
    ? moving
      ? "Move note here"
      : "Add note to selection"
    : a
      ? "Edit note"
      : p
        ? "Resume unsaved note"
        : "Add note to word";
  return [
    {
      id: "note.primary",
      label: primaryLabel,
      group: "Note",
      keys: ["Mod-Enter"],
      scope: ["editor"],
      run: primary,
    },
    ...kindOrder.map(
      (kind): Command => ({
        id: "note.add." + kind,
        label: "Add " + kinds[kind].toLowerCase() + " note",
        group: "Note",
        unavailable: () => (range().empty ? "Select words first" : moving && "Finish moving first"),
        run: () => startNote(kind),
      }),
    ),
    {
      id: "note.save",
      label: "Save note",
      group: "Note",
      keys: ["Mod-Enter"],
      scope: ["composer"],
      unavailable: () => !composerOpen() && "Open a note first",
      run: commit,
    },
    {
      id: "note.close",
      label: "Close note",
      group: "Note",
      keys: ["Escape"],
      scope: ["composer"],
      unavailable: () => !composerOpen() && "No note open",
      run: () => closeComposer(),
    },
    ...kindOrder.map(
      (kind, i): Command => ({
        id: "note.kind." + kind,
        label: "Make it a " + kinds[kind].toLowerCase() + " note",
        group: "Note",
        keys: ["Alt-" + (i + 1)],
        scope: ["composer"],
        unavailable: () => !composerOpen() && "Open a note first",
        run: () => setKind(kind),
      }),
    ),
    {
      id: "note.move",
      label: composerOpen() || !p ? "Move note to another phrase" : "Move note to selection",
      group: "Note",
      keys: ["Mod-Shift-Enter"],
      scope: ["composer", "editor"],
      unavailable: () => !draft() && "Open a note first",
      run: () => (composerOpen() ? startMove() : reanchor()),
    },
    {
      id: "note.remove",
      label: composerOpen() ? (p?.id ? "Remove note" : "Discard note") : "Remove note here",
      group: "Note",
      keys: ["Mod-Shift-Backspace"],
      scope: ["composer", "editor"],
      unavailable: () => !composerOpen() && !active() && !draft() && "No note here",
      run: () => (composerOpen() ? removeNote() : removeHere()),
    },
    {
      id: "note.next",
      label: "Next note",
      group: "Note",
      keys: ["Mod-]", "F8"],
      scope: ["global"],
      unavailable: noNotes,
      run: () => navigate(1),
    },
    {
      id: "note.prev",
      label: "Previous note",
      group: "Note",
      keys: ["Mod-[", "Shift-F8"],
      scope: ["global"],
      unavailable: noNotes,
      run: () => navigate(-1),
    },
    {
      id: "edit.undo",
      label: "Undo",
      group: "Edit",
      keys: ["Mod-z"],
      scope: [],
      run: () => {
        closeComposer();
        undo(view);
      },
    },
    {
      id: "edit.redo",
      label: "Redo",
      group: "Edit",
      keys: ["Mod-Shift-z"],
      scope: [],
      run: () => {
        closeComposer();
        redo(view);
      },
    },
    {
      id: "doc.details",
      label: details.hidden ? "Edit authors, language and credits" : "Close details",
      group: "Poem",
      keys: ["Mod-."],
      scope: ["global"],
      run: () => toggleDetails(),
    },
    {
      id: "doc.title",
      label: "Edit title",
      group: "Poem",
      run: () => input("title").select(),
    },
    ...poem.editions.map(
      (e, i): Command => ({
        id: "edition." + i,
        label: "Switch to " + editionName(i),
        group: "Edition",
        keys: i < 9 ? [editionKey(i + 1)] : [],
        scope: ["global"],
        unavailable: () => i === index && "Already here",
        run: () => switchEdition(i),
      }),
    ),
    {
      id: "edition.add",
      label: "Add translation…",
      group: "Edition",
      run: () => {},
      ask: { placeholder: "Language tag, for example en", run: addEdition },
    },
    {
      id: "edition.remove",
      label: "Remove this translation",
      group: "Edition",
      unavailable: () => !index && "Switch to a translation first",
      confirm: () => "Remove the " + edition().language + " translation and its notes?",
      run: removeEdition,
    },
    {
      id: "file.save",
      label: source ? "Save " + fileLabel() : "Save to shared/literature…",
      group: "File",
      keys: ["Mod-s"],
      scope: ["global"],
      run: () => saveFile(),
    },
    {
      id: "file.saveAs",
      label: "Save as a new poem file…",
      group: "File",
      unavailable: () => source && "Already saved as " + fileLabel(),
      run: () => {},
      ask: { placeholder: "File name, for example madaris-ayat", run: (name) => saveFile(name.trim()) },
    },
    {
      id: "file.quickOpen",
      label: "Open poem…",
      group: "File",
      keys: ["Mod-p"],
      scope: ["global"],
      run: quickOpen,
    },
    ...library.map(
      (p): Command => ({
        id: "open." + p.id,
        label: p.title || p.id,
        group: "Poem file",
        confirm: () => unsaved() && "Discard unsaved changes to " + fileLabel() + "?",
        run: () => openPoem(p.id),
      }),
    ),
    {
      id: "file.new",
      label: "New poem",
      group: "File",
      confirm: () => unsaved() && "Discard unsaved changes to " + fileLabel() + "?",
      run: () => replace(newPoem(), "New poem. " + k("Mod-s") + " saves it to shared/literature."),
    },
    {
      id: "file.draft",
      label: "Download draft",
      group: "File",
      keys: ["Mod-Shift-s"],
      scope: ["global"],
      run: () => download(false),
    },
    {
      id: "file.download",
      label: "Download .poem.json",
      group: "File",
      run: () => download(true),
    },
    {
      id: "file.open",
      label: "Open draft or poem file from disk…",
      group: "File",
      keys: ["Mod-o"],
      scope: ["global"],
      run: () => input("file").click(),
    },
    {
      id: "file.restore",
      label: "Restore previous poem",
      group: "File",
      unavailable: () => !localStorage.getItem(previousStorage) && "Nothing to restore",
      run: restorePrevious,
    },
    {
      id: "help.keys",
      label: "Keyboard shortcuts",
      group: "Help",
      keys: ["Mod-/"],
      scope: ["global"],
      run: showCheatsheet,
    },
    {
      id: "help.palette",
      label: "Commands",
      group: "Help",
      keys: ["Mod-k"],
      palette: false,
      run: () => palette.open(),
    },
    {
      id: "focus.poem",
      label: "Back to the poem",
      group: "Help",
      keys: ["Escape"],
      scope: ["global"],
      palette: false,
      run: escape,
    },
  ];
}
function quickOpen() {
  palette.open("", (c) => c.group === "Poem file" || c.id === "file.new");
}
function escape() {
  if (moving) {
    moving = false;
    status("Move cancelled.");
    if (draft()) openComposer();
    return;
  }
  if (!details.hidden) return toggleDetails(false);
  view.focus();
}
function dispatch(e: KeyboardEvent, scope: Scope) {
  if (e.defaultPrevented || e.isComposing) return false;
  for (const c of commands()) {
    // Global shortcuts also fire from the poem and the note, ahead of CodeMirror's own keys.
    const scopes = c.scope ?? [];
    if (!(scopes.includes(scope) || scopes.includes("global"))) continue;
    if (!c.keys?.some((key) => matches(key, e))) continue;
    e.preventDefault();
    e.stopPropagation();
    const reason = c.unavailable?.();
    if (reason) {
      if (typeof reason === "string" && c.id !== "focus.poem") status(reason + ".");
    } else if (c.ask || c.confirm?.()) palette.start(c);
    else c.run();
    return true;
  }
  return false;
}

// ---------- Overlays ----------

const palette = createPalette({
  dialog: el("palette") as HTMLDialogElement,
  commands,
  closed: () => (composerOpen() ? composerUI()?.focus() : view.focus()),
});
function showCheatsheet() {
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
    ["Note", "Alt-1 … Alt-3", "Kind: general, meaning, person"],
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
        .filter((c) => !(c.id.startsWith("note.kind.") || c.id.startsWith("edition.")))
        .map((c) => [c.keys!.map(k).join("  "), sheetLabel(c)]);
      for (const [g, keys, text] of extra)
        if (g === group) rows.push([keys.split(" … ").map(k).join(" … "), text]);
      for (const [keys, text] of rows) {
        const dt = document.createElement("dt");
        dt.append(...keys.split("  ").map((s) => Object.assign(document.createElement("kbd"), { textContent: s })));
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
function sheetLabel(c: Command) {
  const labels: Record<string, string> = {
    "note.primary": "Add a note, or edit the note under the caret",
    "note.save": "Save note (while writing)",
    "note.close": "Close note, keep unsaved text",
    "note.move": "Move a note to another phrase",
    "note.remove": "Remove or discard a note",
    "doc.details": "Authors, language and credits",
    "focus.poem": "Back to the poem",
  };
  return labels[c.id] ?? c.label;
}
cheatsheet.addEventListener("close", () => view.focus());

// ---------- Rail and status bar ----------

const rail = createRail(el("rail"), {
  className: noteClass,
  phrase: (m) => view.state.sliceDoc(m.from, m.to),
  person: personName,
  open: inspect,
});
function renderRail() {
  rail.render(ordered(all()));
  rail.active(active()?.id);
}
let toast: ReturnType<typeof setTimeout> | undefined;
function status(message: string) {
  const hint = el("hint");
  hint.textContent = message;
  hint.classList.add("toast");
  clearTimeout(toast);
  toast = setTimeout(() => {
    hint.classList.remove("toast");
    toast = undefined;
    refreshStatus();
  }, 4500);
}
function hints(): [string, string][] {
  const p = draft();
  const a = active();
  const r = range();
  if (moving) return [["Mod-Enter", "move note here"], ["Escape", "cancel"]];
  if (composerOpen()) return [["Mod-Enter", "save"], ["Escape", "close"]];
  if (!r.empty)
    return overlap()
      ? [["Mod-Enter", "select the noted phrase"]]
      : [["Mod-Enter", "add note"], ["Mod-k", "more"]];
  if (a)
    return [
      ["Mod-Enter", "edit note"],
      ["Mod-Shift-Backspace", "remove"],
      ["Mod-]", "next"],
    ];
  if (p) return [["Mod-Enter", "resume unsaved note"], ["Mod-]", "next note"]];
  return [
    ["Mod-Enter", "note this word"],
    ["Mod-k", "commands"],
    ["Mod-/", "shortcuts"],
  ];
}
function refreshStatus() {
  rail.active(active()?.id);
  if (!toast)
    el("hint").replaceChildren(
      ...hints().map(([key, text]) => {
        const span = document.createElement("span");
        span.append(Object.assign(document.createElement("kbd"), { textContent: k(key) }), " " + text);
        return span;
      }),
    );
  const list = ordered(all());
  const a = active();
  const at = a ? list.findIndex((m) => m.id === a.id) : -1;
  el("position").textContent =
    at >= 0
      ? "Note " + (at + 1) + " of " + list.length + " · " + kinds[a!.note.kind]
      : list.length + (list.length === 1 ? " note" : " notes");
  el("meta").textContent =
    editionName(index) +
    " · " +
    (rtl(edition().language) ? "RTL" : "LTR") +
    " · " +
    fileLabel() +
    (!saved
      ? " · Not backed up — download a draft"
      : unsaved()
        ? " · Unsaved — " + k("Mod-s") + " to save"
        : source
          ? " · Saved"
          : "");
  el("meta").classList.toggle("warn", !saved);
  document.title = (unsaved() ? "● " : "") + (poem.title || fileLabel()) + " — Literature editor";
}

// ---------- Wiring ----------

document.addEventListener("keydown", (e) => {
  if (e.isComposing) return;
  if (matches("Mod-k", e)) {
    e.preventDefault();
    if (palette.isOpen) palette.close();
    else {
      cheatsheet.open && cheatsheet.close();
      palette.open();
    }
    return;
  }
  if (palette.isOpen || cheatsheet.open) return;
  dispatch(e, "global");
});
for (const [id, key] of credits)
  el(id).oninput = () => {
    edition()[key] = input(id).value;
    save();
  };
el("lang").onchange = () => {
  view.dispatch({ effects: direction.reconfigure(attributes()) });
  metadata();
  refreshStatus();
};
input("title").oninput = () => {
  poem.title = input("title").value;
  save();
};
input("title").onkeydown = (e) => {
  if (e.key === "Enter" || e.key === "ArrowDown") {
    e.preventDefault();
    view.focus();
  }
};
authors.oninput = () => {
  poem.authors = authors.value
    .split("\n")
    .map((s) => s.trim())
    .filter(Boolean);
  save();
};
details.addEventListener("keydown", (e) => {
  if (e.key === "Enter" && !(e.target instanceof HTMLTextAreaElement)) {
    e.preventDefault();
    toggleDetails(false);
  }
});
el("commands").onclick = () => palette.open();
input("file").onchange = async () => {
  try {
    const file = input("file").files?.[0];
    if (file) replace(JSON.parse(await file.text()), "Opened " + file.name);
  } catch (e) {
    status(e instanceof Error ? e.message : String(e));
  } finally {
    input("file").value = "";
  }
};
el("shortcut").textContent = k("Mod-k");
el("rail").querySelector(".empty")!.textContent =
  "No notes yet. Select words and press " + k("Mod-Enter") + ".";
await refreshLibrary();
const restored = localStorage.getItem(storage);
try {
  load(restored ? JSON.parse(restored) : newPoem());
} catch {
  load(newPoem());
  status("The saved draft could not be restored. Open a downloaded draft to recover it.");
}
view.focus();
// First visit: start from the poems the apps already ship.
if (!source && empty() && library.length) quickOpen();
// Pick up changes made on disk (git checkout, another editor) unless there are local edits.
if (source && !unsaved()) {
  const response = await fetch("/api/poems/" + source).catch(() => undefined);
  if (response?.ok && JSON.stringify(await response.json()) !== baseline)
    openPoem(source, fileLabel() + " changed on disk. Reloaded it.");
}
