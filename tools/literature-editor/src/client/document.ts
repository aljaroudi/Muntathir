import { EditorState, StateField, StateEffect, type Extension, type Text } from "@codemirror/state";
import { history, invertedEffects } from "@codemirror/commands";
import type { Edition, Note, Run } from "../poem.ts";

export type Mark = { from: number; to: number; id: string; note: Note };

/**
 * Whole lines spoken in someone's voice (لسان الحال), optionally to someone.
 * `personID` and `addresseeID` are ids in the poem's people.
 */
export type Voice = { from: number; to: number; personID: string; addresseeID?: string };

/** Whether two parts are the same voice: the same speaker, to the same person. */
export const sameVoice = (a: Omit<Voice, "from" | "to">, b: Omit<Voice, "from" | "to">) =>
  a.personID === b.personID && a.addresseeID === b.addresseeID;

/** Snaps parts to whole lines, drops empty ones, and merges touching parts of the same voice. */
export function normalizeVoices(list: Voice[], doc: Text) {
  const result: Voice[] = [];
  for (const v of [...list].sort((a, b) => a.from - b.from)) {
    const from = doc.lineAt(Math.min(v.from, doc.length)).from;
    const to = doc.lineAt(Math.min(Math.max(v.to, from), doc.length)).to;
    if (from >= to) continue;
    const last = result.at(-1);
    if (last && from <= last.to + 1) {
      if (sameVoice(last, v)) last.to = Math.max(last.to, to);
      else if (to > last.to + 1) result.push({ ...v, from: doc.lineAt(last.to + 1).from, to });
      continue;
    }
    result.push({ ...v, from, to });
  }
  return result;
}

export const setVoices = StateEffect.define<Voice[]>();
export const voices = StateField.define<Voice[]>({
  create: () => [],
  update(previous, tr) {
    const replacement = tr.effects.find((effect) => effect.is(setVoices));
    if (replacement) return replacement.value;
    if (!tr.docChanged) return previous;
    const mapped = previous.map((v) => ({
      ...v,
      from: tr.changes.mapPos(v.from, -1),
      to: tr.changes.mapPos(v.to, 1),
    }));
    return normalizeVoices(mapped, tr.newDoc);
  },
});

/** The speaker part that holds `pos`, if any. */
export const voiceAt = (list: Voice[], pos: number) =>
  list.find((v) => v.from <= pos && pos <= v.to);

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
  const parts: Voice[] = [];
  const initial = edition.runs.flatMap((run) => {
    const from = offset;
    offset += run.text.replace(/\r\n?/g, "\n").length;
    if (run.speakerID) {
      const voice = {
        personID: run.speakerID,
        ...(run.addresseeID ? { addresseeID: run.addresseeID } : {}),
      };
      const last = parts.at(-1);
      if (last && sameVoice(last, voice) && last.to === from) last.to = offset;
      else parts.push({ from, to: offset, ...voice });
    }
    return (run.noteIDs ?? []).map((id) => ({
      from,
      to: offset,
      id,
      note: edition.notes[id]!,
    }));
  });
  return EditorState.create({
    doc: edition.runs.map((run) => run.text).join(""),
    extensions: [
      history(),
      marks.init(() => initial),
      voices.init(() => parts),
      invertedEffects.of((tr) =>
        tr.docChanged || tr.effects.some((e) => e.is(setMarks) || e.is(setVoices))
          ? [setMarks.of(tr.startState.field(marks)), setVoices.of(tr.startState.field(voices))]
          : [],
      ),
      extensions,
    ],
  });
}

/**
 * Runs break wherever a note's phrase or a speaker part starts or ends.
 * `order` keeps existing note IDs where they were, so saved files diff cleanly.
 */
export function serialize(state: EditorState, order: string[] = []) {
  const runs: Run[] = [],
    notes: Record<string, Note> = {};
  const all = [...state.field(marks)].sort((a, b) => a.from - b.from || a.to - b.to);
  const parts = state.field(voices);
  const end = state.doc.length;
  const points = [
    ...new Set([
      0,
      end,
      ...all.flatMap((m) => [m.from, m.to]),
      ...parts.flatMap((v) => [v.from, v.to]),
    ]),
  ].sort((a, b) => a - b);
  for (const mark of all) notes[mark.id] = mark.note;
  points.forEach((from, i) => {
    // A note whose phrase was deleted keeps an empty run, so undo can bring it back.
    const empty = all.filter((m) => m.from === m.to && m.from === from).map((m) => m.id);
    if (empty.length) runs.push({ text: "", noteIDs: empty });
    const to = points[i + 1];
    if (to === undefined || to === from) return;
    const text = state.sliceDoc(from, to);
    const noteIDs = all
      .filter((m) => m.from < m.to && m.from <= from && to <= m.to)
      .map((m) => m.id);
    const voice = parts.find((v) => v.from <= from && to <= v.to);
    const speakerID = voice?.personID;
    const addresseeID = voice?.addresseeID;
    const last = runs.at(-1);
    if (
      last &&
      !noteIDs.length &&
      !last.noteIDs &&
      last.speakerID === speakerID &&
      last.addresseeID === addresseeID
    )
      last.text += text;
    else
      runs.push({
        text,
        ...(noteIDs.length ? { noteIDs } : {}),
        ...(speakerID ? { speakerID } : {}),
        ...(addresseeID ? { addresseeID } : {}),
      });
  });
  if (!runs.length) runs.push({ text: "" });
  const rank = new Map(order.map((id, i) => [id, i]));
  const at = (id: string) => rank.get(id) ?? order.length;
  return {
    runs,
    notes: Object.fromEntries(Object.entries(notes).sort(([a], [b]) => at(a) - at(b))),
  };
}

export function conflict(marks: Mark[], from: number, to: number, except?: string) {
  return marks.find(
    (m) => m.id !== except && from < m.to && to > m.from && (from !== m.from || to !== m.to),
  );
}

/** The note the caret or selection sits in, smallest phrase first. */
export function activeMark(marks: Mark[], from: number, to: number, prefer?: string) {
  let best: Mark | undefined;
  for (const m of marks) {
    if (m.from === m.to) continue;
    const inside = from === to ? m.from <= from && from <= m.to : m.from <= from && to <= m.to;
    if (!inside) continue;
    if (m.id === prefer) return m;
    if (!best || m.to - m.from < best.to - best.from) best = m;
  }
  return best;
}

/** Notes in reading order; notes on the same phrase keep a stable order. */
export const ordered = (marks: Mark[]) =>
  [...marks].filter((m) => m.from < m.to).sort((a, b) => a.from - b.from || a.to - b.to);
