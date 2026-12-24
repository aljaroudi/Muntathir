import { Compartment, Prec, StateEffect, StateField } from "@codemirror/state";
import { edition, app, draft, choices, aliases, range, active, all } from "./state.ts";
import {
  EditorView,
  Decoration,
  WidgetType,
  drawSelection,
  placeholder,
  keymap,
} from "@codemirror/view";
import { marks, activeMark, voices, documentState, serialize } from "./document.ts";
import type { Note } from "../poem.ts";
import { anchor, composerExtension, composerUI, setAnchor } from "./composer.ts";
import { personName } from "./editions.ts";
import { k } from "./dom.ts";
import { dispatch } from "./commands.ts";
import { historyKeymap, defaultKeymap } from "@codemirror/commands";
import { save } from "./files.ts";
import { refreshStatus, renderRail } from "./status.ts";
import { suggestMeaning, suggestPerson } from "./suggest.ts";
import { inspect, commit } from "./notes.ts";

export const direction = new Compartment();

export function rtl(lang: string) {
  try {
    return ["Arab", "Hebr", "Syrc", "Thaa", "Nkoo", "Adlm"].includes(
      new Intl.Locale(lang).maximize().script ?? "",
    );
  } catch {
    return /^(ar|fa|he|ur)(-|$)/i.test(lang);
  }
}

export function attributes() {
  const lang = edition().language;
  return EditorView.contentAttributes.of({
    dir: rtl(lang) ? "rtl" : "ltr",
    lang,
    "aria-label": "Poem text",
  });
}

export const decorations = EditorView.decorations.compute([marks, anchor, "selection"], (state) => {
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

/** The «لسان حال …» label above a speaker part. */
export class SpeakerLabel extends WidgetType {
  constructor(
    readonly text: string,
    readonly className: string,
  ) {
    super();
  }
  override get estimatedHeight() {
    return 30;
  }
  override eq(other: SpeakerLabel) {
    return other.text === this.text && other.className === this.className;
  }
  override toDOM() {
    const div = document.createElement("div");
    div.className = "speaker " + this.className;
    div.dir = "auto";
    div.textContent = this.text;
    return div;
  }
}

/** «لسان حال X», and «مخاطبًا Y» when the part addresses someone. */
export function speakerLabel(personID: string, addresseeID?: string) {
  const name = personName(personID) ?? personID;
  const to = addresseeID && (personName(addresseeID) ?? addresseeID);
  if (rtl(edition().language)) return "لسان حال " + name + (to ? " مخاطبًا " + to : "");
  return "In the voice of " + name + (to ? ", addressing " + to : "");
}

/** Redraws speaker labels after a Figure's name changes. */
export const renameFigures = StateEffect.define<null>();
const figureNames = StateField.define({
  create: () => 0,
  update: (n, tr) => (tr.effects.some((e) => e.is(renameFigures)) ? n + 1 : n),
});

export const speakerDecorations = EditorView.decorations.compute([voices, figureNames], (state) => {
  const ranges = state.field(voices).flatMap((v) => {
    const className = speakerClass(v.personID);
    const lines = [];
    for (let pos = v.from; pos <= v.to;) {
      const line = state.doc.lineAt(pos);
      lines.push(Decoration.line({ class: "voiced " + className }).range(line.from));
      pos = line.to + 1;
    }
    const label = Decoration.widget({
      widget: new SpeakerLabel(speakerLabel(v.personID, v.addresseeID), className),
      side: -1,
      block: true,
    });
    return [label.range(v.from), ...lines];
  });
  return Decoration.set(ranges, true);
});

export const husayn = "husayn-ibn-ali";

export function speakerClass(personID: string) {
  return app.poem.people.find((p) => p.id === personID)?.figureID === husayn ? "husayn" : "";
}

/** Notes about Imam al-Husayn read in red, as in the apps. */
export function noteClass(note: Note) {
  const about = (note.personIDs ?? []).some(
    (id) => app.poem.people.find((p) => p.id === id)?.figureID === husayn,
  );
  return note.kind + (about ? " husayn" : "");
}

export function makeState() {
  return documentState(edition(), [
    direction.of(attributes()),
    decorations,
    figureNames,
    speakerDecorations,
    EditorView.lineWrapping,
    drawSelection(),
    placeholder(
      "Type or paste the poem. Select words and press " + k("Mod-Enter") + " to add a note.",
    ),
    Prec.highest(
      EditorView.domEventHandlers({
        keydown: (e) => dispatch(e, "editor"),
      }),
    ),
    keymap.of([...historyKeymap, ...defaultKeymap]),
    composerExtension({
      draft,
      people: () => [...choices.keys()],
      aliases: (name) => aliases.get(name) ?? [],
      changed() {
        save();
        refreshStatus();
      },
      kindChanged: (kind) =>
        kind === "meaning" ? suggestMeaning() : kind === "person" && suggestPerson(),
      picked: () => (draft()?.body.trim() ? composerUI()?.focus("body") : commit()),
      keydown: (e) => dispatch(e, "composer"),
    }),
    EditorView.domEventHandlers({
      click(event) {
        const id = (event.target as Element).closest<HTMLElement>("[data-note]")?.dataset.note;
        if (id && range().empty && !app.moving) inspect(id);
      },
    }),
    EditorView.updateListener.of((update) => {
      const marksChanged =
        update.startState.field(marks) !== update.state.field(marks) ||
        update.startState.field(voices) !== update.state.field(voices);
      const a = update.state.field(anchor);
      // Only edits move the draft's phrase; a newly opened note sets its own anchor.
      if (a && draft() && update.docChanged) Object.assign(draft()!, { from: a.from, to: a.to });
      if (update.docChanged || marksChanged)
        Object.assign(edition(), serialize(update.state, Object.keys(edition().notes)));
      if (update.docChanged || marksChanged || update.selectionSet) save();
      if (marksChanged || update.docChanged) renderRail();
      if (update.selectionSet && !update.docChanged) {
        const a = active();
        if (
          a?.id !== app.focusedNote &&
          !(a && app.focusedNote && sameRange(a.id, app.focusedNote))
        )
          app.focusedNote = undefined;
      }
      refreshStatus();
    }),
  ]);
}

export function sameRange(a: string, b: string) {
  const ma = all().find((m) => m.id === a);
  const mb = all().find((m) => m.id === b);
  return ma && mb && ma.from === mb.from && ma.to === mb.to;
}

export function ensureAnchor() {
  const p = draft();
  if (p && !app.view.state.field(anchor))
    app.view.dispatch({ effects: setAnchor.of({ from: p.from, to: p.to, open: false }) });
}
