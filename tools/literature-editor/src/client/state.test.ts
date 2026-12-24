import { expect, test } from "bun:test";
import { newPoem } from "../poem.ts";
import { app, unsaved } from "./state.ts";

test("switching or reloading poems protects unfinished notes in other editions", () => {
  app.poem = newPoem();
  app.source = "example";
  app.baseline = JSON.stringify(app.poem);
  const note = { from: 0, to: 1, kind: "general" as const, body: "", person: "", dirty: false };
  app.pending = { 1: note };
  expect(unsaved()).toBe(false);
  note.body = "Unfinished";
  note.dirty = true;
  expect(unsaved()).toBe(true);
  app.pending = {};
  expect(unsaved()).toBe(false);
});
