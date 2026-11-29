import { matchFigures } from "./figures.ts";
import { names, separator } from "./combobox.ts";
import { app, all, range, draft, choices, active } from "./state.ts";
import type { Person } from "../poem.ts";
import { conflict, ordered, type Mark, setMarks } from "./document.ts";
import type { Note } from "../poem.ts";
import { setAnchor, composerUI } from "./composer.ts";
import { refreshStatus, status } from "./status.ts";
import { suggestMeaning, suggestPerson } from "./suggest.ts";
import { save } from "./files.ts";
import { k } from "./dom.ts";
import { crossesPart } from "./speakers.ts";
import { isolateHistory } from "@codemirror/commands";
import { Transaction } from "@codemirror/state";
import { uuid } from "../poem.ts";
import { metadata } from "./editions.ts";

export function select(from: number, to = from) {
  app.view.dispatch({ selection: { anchor: from, head: to }, scrollIntoView: true });
  app.view.focus();
}

export function overlap() {
  return conflict(all(), range().from, range().to, app.moving ? draft()?.id : undefined);
}

export function openComposer() {
  const p = draft();
  if (!p) return;
  app.view.dispatch({
    effects: setAnchor.of({ from: p.from, to: p.to, open: true }),
    scrollIntoView: true,
  });
  composerUI()?.sync();
  composerUI()?.focus();
  refreshStatus();
  if (p.kind === "meaning") suggestMeaning();
  if (p.kind === "person") suggestPerson();
}

/** Esc: a clean draft disappears, an edited one stays as a dashed phrase. */
export function closeComposer(focus = true) {
  const p = draft();
  if (p && !p.dirty) delete app.pending[app.index];
  const next = draft();
  // Collapse the phrase selection so the next keystroke doesn't overwrite it.
  const r = range();
  app.view.dispatch({
    effects: setAnchor.of(next ? { from: next.from, to: next.to, open: false } : null),
    ...(focus && !r.empty ? { selection: { anchor: r.to } } : {}),
  });
  if (focus) app.view.focus();
  save();
  refreshStatus();
}

export function inspect(id: string) {
  const m = all().find((m) => m.id === id);
  if (!m) return;
  app.focusedNote = id;
  const p = draft();
  if (p?.dirty && p.id !== id) {
    select(m.from, m.to);
    return status(
      "You have an unsaved note. " + k("Mod-Enter") + " on it to finish, or discard it.",
    );
  }
  if (p?.id !== id) {
    const named = (m.note.personIDs ?? []).map((id) => {
      const person = app.poem.people.find((p) => p.id === id);
      return (
        [...choices].find(([, p]) => p.id === id)?.[0] ?? person?.name ?? person?.figureID ?? id
      );
    });
    app.pending[app.index] = {
      from: m.from,
      to: m.to,
      id,
      kind: m.note.kind,
      body: m.note.body,
      person: named.join(separator),
      dirty: false,
    };
  }
  select(m.from, m.to);
  openComposer();
  save();
}

export function navigate(delta: number) {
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
  const target = list[next]!;
  if (draft()?.dirty && draft()!.id !== target.id) {
    closeComposer(false);
    app.focusedNote = target.id;
    select(target.from, target.to);
  } else inspect(target.id);
}

export function startNote(kind: Note["kind"] = "meaning") {
  const { from, to } = range();
  if (!app.view.state.sliceDoc(from, to).trim()) return status("Select words to add a note.");
  const existing = overlap();
  if (existing) {
    select(existing.from, existing.to);
    return status("That selection crosses a note. Selected the noted phrase instead.");
  }
  if (crossesPart(from, to))
    return status("A note can't cross where a speaker part starts or ends.");
  if (app.moving) return reanchor();
  const p = draft();
  if (p?.dirty) {
    openComposer();
    return status("Finish this note first, or discard it with " + k("Mod-Shift-Backspace") + ".");
  }
  app.pending[app.index] = { from, to, kind, body: "", person: "", dirty: false };
  openComposer();
  save();
}

/** ⌘↵ in the poem does the obvious thing for where the caret is. */
export function primary() {
  if (!range().empty) return startNote();
  if (app.moving) return status("Select the new phrase, then press " + k("Mod-Enter") + ".");
  const p = draft();
  const a = active();
  if (a && (!p?.dirty || p.id === a.id)) return inspect(a.id);
  if (p) return openComposer();
  const word = app.view.state.wordAt(range().head);
  if (!word) return status("Select words to add a note.");
  select(word.from, word.to);
  startNote();
}

export function reanchor() {
  const p = draft();
  if (!p) return;
  const { from, to } = range();
  if (!app.view.state.sliceDoc(from, to).trim()) return status("Select the new phrase first.");
  if (conflict(all(), from, to, p.id)) return status("That selection crosses another note.");
  if (crossesPart(from, to))
    return status("A note can't cross where a speaker part starts or ends.");
  Object.assign(p, { from, to, dirty: true });
  app.moving = false;
  openComposer();
  save();
}

export function startMove() {
  app.moving = true;
  app.view.dispatch({
    effects: setAnchor.of({ from: draft()!.from, to: draft()!.to, open: false }),
  });
  app.view.focus();
  refreshStatus();
}

export function changeMarks(next: Mark[], closing = true) {
  app.view.dispatch({
    effects: [setMarks.of(next), ...(closing ? [setAnchor.of(null)] : [])],
    annotations: [isolateHistory.of("full"), Transaction.userEvent.of("input.annotation")],
  });
}

export function commit() {
  const p = draft();
  if (!p) return;
  const body = p.body.trim();
  // A person note can be just the link from a phrase to a person.
  if (!body && p.kind !== "person") return status("Write the note before saving.");
  if (p.id && !all().some((m) => m.id === p.id))
    return status("This note was removed. Discard the draft or undo the removal.");
  if (
    !app.view.state.sliceDoc(p.from, p.to).trim() ||
    conflict(all(), p.from, p.to, p.id) ||
    crossesPart(p.from, p.to)
  )
    return status(
      "The phrase is no longer valid. Move the note with " + k("Mod-Shift-Enter") + ".",
    );
  const note: Note = { kind: p.kind, body };
  if (p.kind === "person") {
    const values = names(p.person);
    if (!values.length) {
      composerUI()?.focus("person");
      return status("Choose a Figure or type a name.");
    }
    const people = values.map(resolvePerson);
    const problem = people.find((x) => typeof x === "string");
    if (problem) return status(problem);
    note.personIDs = [...new Set(people.map((x) => (x as Person).id))];
  }
  const mark = { from: p.from, to: p.to, id: p.id ?? uuid(), note };
  const next = p.id ? all().map((m) => (m.id === p.id ? mark : m)) : [...all(), mark];
  delete app.pending[app.index];
  app.moving = false;
  changeMarks(next);
  metadata();
  app.focusedNote = mark.id;
  select(mark.to);
  status(p.id ? "Note updated." : "Note added.");
}

/** A picked or typed name → a person in this poem (added if new), or why it can't be. */
export function resolvePerson(value: string): Person | string {
  let person = choices.get(value);
  if (!person) {
    const matching = matchFigures(app.figures, value);
    if (matching.length > 1) return "More than one Figure matches. Pick one from the list.";
    const f = matching[0];
    person = f
      ? (app.poem.people.find((p) => p.figureID === f.id) ?? { id: f.id, figureID: f.id })
      : { id: uuid(), name: value };
  }
  if (!app.poem.people.some((x) => x.id === person!.id)) app.poem.people.push(person);
  return person;
}

export function removeNote(target?: Mark) {
  const p = draft();
  const id = target?.id ?? p?.id;
  if (p && (!target || p.id === target.id)) delete app.pending[app.index];
  app.moving = false;
  if (id && all().some((m) => m.id === id)) {
    changeMarks(all().filter((m) => m.id !== id));
    status("Note removed · " + k("Mod-z") + " to undo");
  } else {
    app.view.dispatch({ effects: setAnchor.of(null) });
    status("Draft discarded.");
  }
  app.view.focus();
  save();
}

/** In the poem, ⌘⇧⌫ acts on the note under the caret, or the draft there. */
export function removeHere() {
  const a = active();
  const p = draft();
  const r = range();
  if (a) return removeNote(a);
  if (p && p.from <= r.from && r.to <= p.to) return removeNote();
  status("Put the caret in a noted phrase to remove its note.");
}
