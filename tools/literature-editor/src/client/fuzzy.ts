// Folds case, Arabic diacritics and letter variants so "ابن" finds "إبن" and "زين العابدين" finds "زَيْن".
export function fold(text: string) {
  return text
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[̀-ͯؐ-ًؚ-ٰٟۖ-ۭـ]/g, "")
    .replace(/[أإآٱ]/g, "ا")
    .replace(/ى/g, "ي")
    .replace(/ة/g, "ه")
    .replace(/ؤ/g, "و")
    .replace(/ئ/g, "ي");
}

const boundary = /[\s·\-_/(),.:]/;

/** Higher is better; null means no match. Substrings beat scattered subsequences. */
export function score(query: string, text: string): number | null {
  const q = fold(query).trim();
  if (!q) return 0;
  const t = fold(text);
  const direct = t.indexOf(q);
  if (direct >= 0)
    return (
      1000 - direct + (direct === 0 || boundary.test(t[direct - 1]!) ? 200 : 0) - t.length / 100
    );
  let total = 0,
    last = -2,
    at = 0;
  for (const ch of q) {
    if (ch === " ") continue;
    const found = t.indexOf(ch, at);
    if (found < 0) return null;
    total += found === last + 1 ? 8 : 1;
    if (found === 0 || boundary.test(t[found - 1]!)) total += 6;
    last = found;
    at = found + 1;
  }
  return total - t.length / 100;
}

/** `aliases` are other names for an item. They match only as substrings, to keep noise down. */
export function rank<T>(
  items: T[],
  query: string,
  text: (item: T) => string,
  aliases: (item: T) => string[] = () => [],
) {
  const q = fold(query).trim();
  function best(item: T) {
    const scores = [
      score(query, text(item)),
      ...aliases(item)
        .filter((a) => q && fold(a).includes(q))
        .map((a) => score(query, a)),
    ].filter((s) => s !== null);
    return scores.length ? Math.max(...scores) : null;
  }
  return items
    .map((item, order) => ({ item, order, s: best(item) }))
    .filter((r) => r.s !== null)
    .sort((a, b) => b.s! - a.s! || a.order - b.order)
    .map((r) => r.item);
}
