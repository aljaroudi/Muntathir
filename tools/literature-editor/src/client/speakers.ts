import { range, app, all, parts, choices, aliases } from "./state.ts";
import type { Person } from "../poem.ts";
import { status } from "./status.ts";
import { palette } from "./commands.ts";
import { type Voice, setVoices, normalizeVoices } from "./document.ts";
import { isolateHistory } from "@codemirror/commands";
import { Transaction } from "@codemirror/state";
import { metadata } from "./editions.ts";
import { speakerLabel } from "./view.ts";
import { k } from "./dom.ts";
import type { Command } from "./keys.ts";
import { resolvePerson } from "./notes.ts";

/** The whole lines the selection or caret touches. A selection ending at a line start stops before it. */
export function selectedLines() {
  const { from, to } = range();
  const doc = app.view.state.doc;
  const last = to > from && doc.lineAt(to).from === to ? to - 1 : to;
  return { from: doc.lineAt(from).from, to: doc.lineAt(last).to };
}

/** A note whose phrase would be cut by a part edge at `from` or `to`. */
export function cutNote(from: number, to: number) {
  return all().find((m) => (m.from < from && from < m.to) || (m.from < to && to < m.to));
}

/** A part edge inside a phrase would split its note across two runs. */
export function crossesPart(from: number, to: number) {
  return parts().some((v) => (from < v.from && v.from < to) || (from < v.to && v.to < to));
}

export function startSpeaker() {
  const { from, to } = selectedLines();
  if (!app.view.state.sliceDoc(from, to).trim())
    return status("Put the caret on a line of the poem.");
  const cut = cutNote(from, to);
  if (cut)
    return status(
      "Those lines would split the note on «" +
        app.view.state.sliceDoc(cut.from, cut.to) +
        "». Include its whole phrase.",
    );
  palette.open((c) => c.group === "Speaker" && c.id !== "speaker.set", "Who is speaking?");
}

/** Gives the voice in these lines a new speaker, or the poet's own voice. The addressee is asked next. */
export function setSpeaker(person: Person | null) {
  const { from, to } = selectedLines();
  if (cutNote(from, to)) return status("Those lines would split a note. Include its whole phrase.");
  const next = outside(from, to);
  if (person) next.push({ from, to, personID: person.id });
  change(next);
  if (!person) return status("The poet's own voice · " + k("Mod-z") + " to undo");
  status(speakerLabel(person.id) + " · " + k("Mod-z") + " to undo");
  palette.open(
    (c) => c.group === "Addressee" && c.id !== "addressee.set",
    "Who are they addressing? Esc to skip",
  );
}

/** Who the speaker addresses in these lines, or no one in particular. */
export function setAddressee(person: Person | null) {
  const { from, to } = selectedLines();
  const inside = parts().filter((v) => v.from <= to && from <= v.to);
  if (!inside.length) return status("These lines have no speaker. Set one first.");
  const next = outside(from, to);
  for (const v of inside)
    next.push({
      from: Math.max(v.from, from),
      to: Math.min(v.to, to),
      personID: v.personID,
      ...(person ? { addresseeID: person.id } : {}),
    });
  change(next);
  const voice = inside[0]!;
  status(speakerLabel(voice.personID, person?.id) + " · " + k("Mod-z") + " to undo");
}

/** The parts with the lines `from`–`to` cut out. */
function outside(from: number, to: number) {
  return parts().flatMap((v) => {
    if (v.to < from || v.from > to) return [v];
    const kept: Voice[] = [];
    if (v.from < from) kept.push({ ...v, to: from - 1 });
    if (v.to > to) kept.push({ ...v, from: to + 1 });
    return kept;
  });
}

function change(next: Voice[]) {
  app.view.dispatch({
    effects: setVoices.of(normalizeVoices(next, app.view.state.doc)),
    annotations: [isolateHistory.of("full"), Transaction.userEvent.of("input.annotation")],
  });
  metadata();
  app.view.focus();
}

const noSpeaker = () => {
  const { from, to } = selectedLines();
  return !parts().some((v) => v.from <= to && from <= v.to) && "These lines have no speaker";
};

/** A picked or typed name → `then(person)`, or why it can't be. */
const picking = (then: (person: Person) => unknown) => (value: string) => {
  const person = resolvePerson(value.trim());
  if (typeof person === "string") return status(person);
  then(person);
};

export function speakerCommands(): Command[] {
  const speaker = picking(setSpeaker);
  const addressee = picking(setAddressee);
  return [
    {
      id: "speaker.set",
      label: "Set speaker (لسان الحال) for these lines",
      group: "Speaker",
      keys: ["Mod-Shift-l"],
      scope: ["editor"],
      run: startSpeaker,
    },
    {
      id: "speaker.clear",
      label: "The poet's own voice",
      group: "Speaker",
      unavailable: noSpeaker,
      run: () => setSpeaker(null),
    },
    ...[...choices.keys()].map((name): Command => ({
      id: "speaker." + name,
      label: name,
      aliases: aliases.get(name),
      group: "Speaker",
      run: () => speaker(name),
    })),
    {
      id: "speaker.other",
      label: "Someone else…",
      group: "Speaker",
      run: () => {},
      ask: { placeholder: "Speaker's name", run: (name) => name.trim() && speaker(name) },
    },
    {
      id: "addressee.set",
      label: "Set who these lines address",
      group: "Addressee",
      keys: ["Mod-Shift-y"],
      scope: ["editor"],
      unavailable: noSpeaker,
      run: () =>
        palette.open(
          (c) => c.group === "Addressee" && c.id !== "addressee.set",
          "Who are they addressing?",
        ),
    },
    {
      id: "addressee.none",
      label: "No one in particular",
      group: "Addressee",
      unavailable: noSpeaker,
      run: () => setAddressee(null),
    },
    ...[...choices.keys()].map((name): Command => ({
      id: "addressee." + name,
      label: name,
      aliases: aliases.get(name),
      group: "Addressee",
      unavailable: noSpeaker,
      run: () => addressee(name),
    })),
    {
      id: "addressee.other",
      label: "Someone else…",
      group: "Addressee",
      unavailable: noSpeaker,
      run: () => {},
      ask: { placeholder: "Addressee's name", run: (name) => name.trim() && addressee(name) },
    },
  ];
}
