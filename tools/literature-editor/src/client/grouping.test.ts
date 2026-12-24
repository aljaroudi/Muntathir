import { expect, test } from "bun:test";
import { byAuthor, byline } from "./grouping.ts";

test("joins co-authors the way the locale lists names", () => {
  expect(byline(["A", "B", "C"], "en")).toBe("A, B, and C");
  expect(byline(["A"], "en")).toBe("A");
});

test("groups by byline, sorts groups and titles, keeps co-written poems under the joint byline", () => {
  const groups = byAuthor(
    [
      { id: "z", title: "Zeta", authors: ["Basim"] },
      { id: "a", title: "Alpha", authors: ["Basim"] },
      { id: "j", title: "Joint", authors: ["Ahmad", "Basim"] },
      { id: "c", title: "Gamma", authors: ["Ahmad"] },
    ],
    "en",
  );
  expect(groups.map(([name, poems]) => [name, poems.map((p) => p.id)])).toEqual([
    ["Ahmad", ["c"]],
    ["Ahmad and Basim", ["j"]],
    ["Basim", ["a", "z"]],
  ]);
});
