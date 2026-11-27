import { expect, test } from "bun:test";
import { fold, rank, score } from "./fuzzy";
import { activeMark, ordered } from "./document";

const note = { kind: "general" as const, body: "x" };

test("fuzzy matching folds Arabic diacritics and letter variants", () => {
  expect(fold("زَيْنُ العابِدين")).toBe("زين العابدين");
  expect(score("ابن", "إبن الرومي")).not.toBeNull();
  expect(score("xyz", "Add note")).toBeNull();
});

test("substring and word-start matches rank above scattered letters", () => {
  const commands = ["Download draft", "Add translation…", "Next note", "Add note to selection"];
  expect(rank(commands, "note", (s) => s)).toEqual(["Add note to selection", "Next note"]);
  expect(rank(["Draft notes", "Next note"], "nn", (s) => s)[0]).toBe("Next note");
  expect(rank(commands, "atr", (s) => s)).toContain("Add translation…");
  expect(rank(commands, "", (s) => s)).toEqual(commands);
});

test("the active note is the smallest phrase around the caret or selection", () => {
  const marks = [
    { from: 0, to: 10, id: "outer", note },
    { from: 2, to: 5, id: "inner", note },
    { from: 2, to: 5, id: "twin", note },
    { from: 12, to: 15, id: "later", note },
  ];
  expect(activeMark(marks, 3, 3)?.id).toBe("inner");
  expect(activeMark(marks, 3, 3, "twin")?.id).toBe("twin");
  expect(activeMark(marks, 1, 8)?.id).toBe("outer");
  expect(activeMark(marks, 15, 15)?.id).toBe("later");
  expect(activeMark(marks, 11, 11)).toBeUndefined();
  expect(activeMark(marks, 8, 13)).toBeUndefined();
  expect(ordered(marks).map((m) => m.id)).toEqual(["outer", "inner", "twin", "later"]);
});
