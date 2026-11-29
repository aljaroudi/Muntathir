import { expect, test } from "bun:test";
import type { Transaction } from "@codemirror/state";
import { undo, redo, isolateHistory } from "@codemirror/commands";
import type { Run } from "../poem";
import {
  documentState,
  marks,
  setMarks,
  serialize,
  conflict,
  voices,
  setVoices,
  normalizeVoices,
  activeMark,
  ordered,
  type Mark,
} from "./document";
const read = (path: string) => Bun.file(`${import.meta.dir}/../../../../shared/${path}`).json();
const fixture = await read("fixtures/bilingual-poem.json");
test("all bundled poems and bilingual editions preserve text and exact anchors", async () => {
  for (const poem of [
    fixture,
    ...(await Promise.all(
      ["madaris-ayat", "ghayr-husayn", "hadha-alladhi"].map((id) =>
        read("literature/" + id + ".poem.json"),
      ),
    )),
  ]) {
    for (const edition of poem.editions) {
      const state = documentState(edition);
      const result = serialize(state);
      expect(result.runs.map((r: Run) => r.text).join("")).toBe(state.doc.toString());
      expect(result.notes).toEqual(edition.notes);
      expect(result.runs.filter((r: Run) => r.noteIDs)).toEqual(
        edition.runs.filter((r: Run) => r.noteIDs),
      );
    }
  }
});
test("boundary insertions, multiline edits, deletion and history restore both phrase notes", () => {
  let state = documentState(fixture.editions[0]);
  const target = {
    get state() {
      return state;
    },
    dispatch(tr: Transaction) {
      state = tr.state;
    },
  };
  const original = state.field(marks)[0]!;
  const edit = (from: number, to: number, insert: string) =>
    target.dispatch(
      state.update({
        changes: { from, to, insert },
        annotations: isolateHistory.of("full"),
      }),
    );
  edit(original.to, original.to, "outside");
  edit(original.from, original.from, "line\n");
  const pair = state.field(marks).slice(0, 2) as [Mark, Mark];
  expect(pair[0].from).toBe(original.from + 5);
  expect(pair[0].to).toBe(original.to + 5);
  expect(conflict(pair, pair[0].from, pair[0].to)).toBeUndefined();
  expect(conflict(pair, pair[0].from + 1, pair[0].to)).toBeTruthy();
  edit(pair[0].from, pair[0].to, "");
  expect(state.field(marks)).toHaveLength(1);
  undo(target);
  expect(state.field(marks).slice(0, 2)).toEqual(pair);
  redo(target);
  expect(state.field(marks)).toHaveLength(1);
  undo(target);
  const previous = state.field(marks);
  target.dispatch(
    state.update({
      effects: setMarks.of([{ ...pair[0], from: 0, to: 1 }, ...previous.slice(1)]),
    }),
  );
  undo(target);
  expect(state.field(marks)).toEqual(previous);
});

test("re-serializing a bundled poem after an edit keeps note order", async () => {
  for (const id of ["madaris-ayat", "ghayr-husayn", "hadha-alladhi"]) {
    const poem = await read("literature/" + id + ".poem.json");
    for (const edition of poem.editions) {
      let state = documentState(edition);
      state = state.update({ changes: { from: state.doc.length, insert: " " } }).state;
      const result = serialize(state, Object.keys(edition.notes));
      expect(Object.keys(result.notes)).toEqual(Object.keys(edition.notes));
    }
  }
});

test("speaker parts survive edits as whole lines, round-trip, and undo with the text", () => {
  const edition = fixture.editions[1];
  let state = documentState(edition);
  expect(state.field(voices)).toEqual([
    { from: 7, to: 38, personID: "ali", addresseeID: "traveller" },
  ]);
  expect(serialize(state).runs).toEqual(edition.runs);
  // Typing inside and at the end of the part keeps it on whole lines.
  state = state.update({ changes: { from: state.doc.length, insert: "!" } }).state;
  expect(state.field(voices)).toEqual([
    { from: 7, to: 39, personID: "ali", addresseeID: "traveller" },
  ]);
  // Removing the blank line above keeps the part on its own line.
  const closer = state.update({ changes: { from: 6, to: 7 } }).state;
  expect(closer.field(voices)).toEqual([
    { from: 6, to: 38, personID: "ali", addresseeID: "traveller" },
  ]);
  // Joining the part's line onto the poet's line makes the whole joined line the part.
  const joined = closer.update({ changes: { from: 5, to: 6 } }).state;
  expect(joined.field(voices)).toEqual([
    { from: 0, to: 37, personID: "ali", addresseeID: "traveller" },
  ]);
  // Removing the speaker is one undoable step.
  const cleared = state.update({
    effects: setVoices.of([]),
    annotations: isolateHistory.of("full"),
  }).state;
  expect(serialize(cleared).runs.some((r: Run) => r.speakerID)).toBe(false);
  let restored = cleared;
  undo({ state: cleared, dispatch: (tr) => (restored = tr.state) });
  expect(restored.field(voices)).toEqual([
    { from: 7, to: 39, personID: "ali", addresseeID: "traveller" },
  ]);
});

test("a part's addressee round-trips, and parts to different people stay apart", () => {
  const edition = structuredClone(fixture.editions[1]);
  let state = documentState(edition);
  // The same speaker addressing someone else on the next lines starts a new part.
  state = state.update({ changes: { from: state.doc.length, insert: "\nTo you" } }).state;
  const end = state.doc.length;
  state = state.update({
    effects: setVoices.of([
      { ...state.field(voices)[0]!, to: 38 },
      { from: 39, to: end, personID: "ali" },
    ]),
  }).state;
  expect(state.field(voices)).toEqual([
    { from: 7, to: 38, personID: "ali", addresseeID: "traveller" },
    { from: 39, to: end, personID: "ali" },
  ]);
  const runs = serialize(state).runs;
  expect(runs.at(-1)).toEqual({ text: "To you", speakerID: "ali" });
  expect(runs.at(-2)).toEqual({ text: "\n" });
  expect(runs.at(-3)?.addresseeID).toBe("traveller");
  expect(documentState({ ...edition, runs }).field(voices)).toEqual(state.field(voices));
  // Touching parts of the same speaker and addressee merge into one.
  const merged = state.update({
    effects: setVoices.of(
      normalizeVoices(
        state.field(voices).map((v) => ({ ...v, addresseeID: "traveller" })),
        state.doc,
      ),
    ),
  }).state;
  expect(merged.field(voices)).toEqual([
    { from: 7, to: end, personID: "ali", addresseeID: "traveller" },
  ]);
});

test("the active note is the smallest phrase around the caret or selection", () => {
  const note = { kind: "general" as const, body: "x" };
  const list = [
    { from: 0, to: 10, id: "outer", note },
    { from: 2, to: 5, id: "inner", note },
    { from: 2, to: 5, id: "twin", note },
    { from: 12, to: 15, id: "later", note },
  ];
  expect(activeMark(list, 3, 3)?.id).toBe("inner");
  expect(activeMark(list, 3, 3, "twin")?.id).toBe("twin");
  expect(activeMark(list, 1, 8)?.id).toBe("outer");
  expect(activeMark(list, 15, 15)?.id).toBe("later");
  expect(activeMark(list, 11, 11)).toBeUndefined();
  expect(activeMark(list, 8, 13)).toBeUndefined();
  expect(ordered(list).map((m) => m.id)).toEqual(["outer", "inner", "twin", "later"]);
});
