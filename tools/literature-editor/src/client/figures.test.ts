import { expect, test } from "bun:test";
import { matchFigures, searchNames } from "./figures";
import { rank } from "./fuzzy";
import type { Figure } from "./state";

const { people } = await Bun.file(
  `${import.meta.dir}/../../../../shared/figures/figures.json`,
).json();
const figures = (people as Figure[]).filter((f) => f.verified);
const ids = (value: string) => matchFigures(figures, value).map((f) => f.id);
const search = (query: string) => rank(figures, query, (f) => f.id, searchNames).map((f) => f.id);

test("a laqab or kunya finds its Figure", () => {
  expect(search("أمير المؤمنين")[0]).toBe("ali-ibn-abi-talib");
  expect(search("ابو الفضل")[0]).toBe("abbas-ibn-ali");
  expect(ids("أمير المؤمنين")).toEqual(["ali-ibn-abi-talib"]);
});

test("shared titles list every Figure and bare first names link nobody", () => {
  expect(ids("سيد الشهداء")).toEqual(["husayn-ibn-ali", "hamza-ibn-abd-al-muttalib"]);
  expect(ids("موسى")).toEqual([]);
});

test("other names match as substrings only, not scattered letters", () => {
  expect(
    rank(
      ["x"],
      "ac",
      (s) => s,
      () => ["abc"],
    ),
  ).toEqual([]);
});
