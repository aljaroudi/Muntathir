import { expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { undo, redo, isolateHistory } from "@codemirror/commands";
import {
  documentState,
  marks,
  setMarks,
  serialize,
  conflict,
} from "./document";
const read = (path: string) =>
  JSON.parse(
    readFileSync(new URL("../../shared/" + path, import.meta.url), "utf8"),
  );
const fixture = read("fixtures/bilingual-poem.json");
test("all bundled poems and bilingual editions preserve text and exact anchors", () => {
  for (const poem of [
    fixture,
    ...["madaris-ayat", "ghayr-husayn", "hadha-alladhi"].map((id) =>
      read("literature/" + id + ".poem.json"),
    ),
  ]) {
    for (const edition of poem.editions) {
      const state = documentState(edition);
      const result = serialize(state);
      expect(result.runs.map((r) => r.text).join("")).toBe(
        state.doc.toString(),
      );
      expect(result.notes).toEqual(edition.notes);
      expect(result.runs.filter((r) => r.noteIDs)).toEqual(
        edition.runs.filter((r) => r.noteIDs),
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
    dispatch(tr) {
      state = tr.state;
    },
  };
  const original = state.field(marks)[0];
  const edit = (from, to, insert) =>
    target.dispatch(
      state.update({
        changes: { from, to, insert },
        annotations: isolateHistory.of("full"),
      }),
    );
  edit(original.to, original.to, "outside");
  edit(original.from, original.from, "line\n");
  const pair = state.field(marks).slice(0, 2);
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
      effects: setMarks.of([
        { ...pair[0], from: 0, to: 1 },
        ...previous.slice(1),
      ]),
    }),
  );
  undo(target);
  expect(state.field(marks)).toEqual(previous);
});

test("re-serializing a bundled poem after an edit keeps note order", () => {
  for (const id of ["madaris-ayat", "ghayr-husayn", "hadha-alladhi"]) {
    const poem = read("literature/" + id + ".poem.json");
    for (const edition of poem.editions) {
      let state = documentState(edition);
      state = state.update({ changes: { from: state.doc.length, insert: " " } }).state;
      const result = serialize(state, Object.keys(edition.notes));
      expect(Object.keys(result.notes)).toEqual(Object.keys(edition.notes));
    }
  }
});
