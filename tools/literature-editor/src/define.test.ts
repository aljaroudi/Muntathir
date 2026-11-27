import { expect, test } from "bun:test";
import { prompt, tidy } from "./define";

test("the prompt carries the poem, the lines and the house style", () => {
  const text = prompt({
    title: "هذا الذي تعرف البطحاء وطأته",
    authors: ["الفرزدق"],
    language: "ar",
    phrase: "البطحاء",
    context: "هذا الذي تعرف البطحاء وطأته\nوالبيت يعرفه والحل والحرم",
    examples: [{ phrase: "العلم", body: "الجبل أو الراية يُهتدى بها." }],
  });
  expect(text).toContain("Poem: هذا الذي تعرف البطحاء وطأته");
  expect(text).toContain("Poet: الفرزدق");
  expect(text).toContain("- العلم → الجبل أو الراية يُهتدى بها.");
  expect(text).toContain("والبيت يعرفه والحل والحرم");
  expect(text.endsWith("Gloss this phrase: البطحاء")).toBe(true);
  expect(text).not.toContain("\n\n\n");
});

test("tidy strips echoes, quotes and line breaks", () => {
  expect(tidy("«البطحاء → مسيل الوادي.»", "البطحاء")).toBe("مسيل الوادي.");
  expect(tidy("مسيل\nالوادي.", "x")).toBe("مسيل الوادي.");
});
