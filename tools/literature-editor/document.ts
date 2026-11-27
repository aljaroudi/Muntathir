import { EditorState, StateField, StateEffect } from "@codemirror/state";
import type { Extension } from "@codemirror/state";
import { history, invertedEffects } from "@codemirror/commands";

export type Note = {
  kind: "general" | "person" | "meaning";
  body: string;
  personID?: string;
};
type Run = { text: string; noteIDs?: string[] };
export type Edition = {
  runs: Run[];
  notes: Record<string, Note>;
  language: string;
  source: string;
  translator: string;
};
export type Mark = { from: number; to: number; id: string; note: Note };

export const setMarks = StateEffect.define<Mark[]>();
export const marks = StateField.define<Mark[]>({
  create: () => [],
  update(previous, tr) {
    const replacement = tr.effects.find((effect) => effect.is(setMarks));
    if (replacement) return replacement.value;
    if (!tr.docChanged) return previous;
    return previous.flatMap((mark) => {
      const from = tr.changes.mapPos(mark.from, 1);
      const to = tr.changes.mapPos(mark.to, -1);
      if (mark.from === mark.to) return [{ ...mark, from, to: from }];
      return from < to ? [{ ...mark, from, to }] : [];
    });
  },
});

export function documentState(edition: Edition, extensions: Extension = []) {
  let offset = 0;
  const initial = edition.runs.flatMap((run) => {
    const from = offset;
    offset += run.text.replace(/\r\n?/g, "\n").length;
    return (run.noteIDs ?? []).map((id) => ({
      from,
      to: offset,
      id,
      note: edition.notes[id],
    }));
  });
  return EditorState.create({
    doc: edition.runs.map((run) => run.text).join(""),
    extensions: [
      history(),
      marks.init(() => initial),
      invertedEffects.of((tr) =>
        tr.docChanged || tr.effects.some((e) => e.is(setMarks))
          ? [setMarks.of(tr.startState.field(marks))]
          : [],
      ),
      extensions,
    ],
  });
}

/** `order` keeps existing note IDs where they were, so saved files diff cleanly. */
export function serialize(state: EditorState, order: string[] = []) {
  const runs: Run[] = [],
    notes: Record<string, Note> = {};
  let pos = 0;
  let previous: Mark | undefined;
  for (const mark of [...state.field(marks)].sort(
    (a, b) => a.from - b.from || a.to - b.to,
  )) {
    if (pos < mark.from) runs.push({ text: state.sliceDoc(pos, mark.from) });
    if (previous?.from !== mark.from || previous.to !== mark.to)
      runs.push({ text: state.sliceDoc(mark.from, mark.to), noteIDs: [] });
    runs.at(-1)!.noteIDs!.push(mark.id);
    previous = mark;
    notes[mark.id] = mark.note;
    pos = mark.to;
  }
  if (pos < state.doc.length || !runs.length)
    runs.push({ text: state.sliceDoc(pos) });
  const rank = new Map(order.map((id, i) => [id, i]));
  const at = (id: string) => rank.get(id) ?? order.length;
  return {
    runs,
    notes: Object.fromEntries(
      Object.entries(notes).sort(([a], [b]) => at(a) - at(b)),
    ),
  };
}

export function conflict(
  marks: Mark[],
  from: number,
  to: number,
  except?: string,
) {
  return marks.find(
    (m) =>
      m.id !== except &&
      from < m.to &&
      to > m.from &&
      (from !== m.from || to !== m.to),
  );
}

/** The note the caret or selection sits in, smallest phrase first. */
export function activeMark(
  marks: Mark[],
  from: number,
  to: number,
  prefer?: string,
) {
  let best: Mark | undefined;
  for (const m of marks) {
    if (m.from === m.to) continue;
    const inside =
      from === to
        ? m.from <= from && from <= m.to
        : m.from <= from && to <= m.to;
    if (!inside) continue;
    if (m.id === prefer) return m;
    if (!best || m.to - m.from < best.to - best.from) best = m;
  }
  return best;
}

/** Notes in reading order; notes on the same phrase keep a stable order. */
export const ordered = (marks: Mark[]) =>
  [...marks]
    .filter((m) => m.from < m.to)
    .sort((a, b) => a.from - b.from || a.to - b.to);
