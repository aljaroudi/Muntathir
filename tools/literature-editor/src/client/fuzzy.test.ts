import { expect, test } from "bun:test";
import { fold, rank, score } from "./fuzzy";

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
