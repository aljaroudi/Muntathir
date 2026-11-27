export const mac = typeof navigator !== "undefined" && /Mac|iPhone|iPad/.test(navigator.platform);

/** A key spec like "Mod-Shift-Enter". Mod is ⌘ on Mac and Ctrl elsewhere. */
export type Key = string;
export type Scope = "editor" | "composer" | "global";
export type Command = {
  id: string;
  label: string;
  /** Other names the palette search also finds it by. */
  aliases?: string[];
  group: string;
  keys?: Key[];
  /** Where the shortcut fires. Palette always can run a command. */
  scope?: Scope[];
  /** Returns a reason when the command can't run right now. */
  unavailable?: () => string | false | undefined | null;
  run: () => unknown;
  /** Ask for a value in the palette before running. */
  ask?: { placeholder: string; run: (value: string) => unknown };
  /** Ask for a second Enter in the palette before running. */
  confirm?: () => string | false | undefined;
  palette?: boolean;
};

const symbols: Record<string, string> = mac
  ? { Mod: "⌘", Shift: "⇧", Alt: "⌥", Ctrl: "⌃" }
  : { Mod: "Ctrl+", Shift: "Shift+", Alt: "Alt+", Ctrl: "Ctrl+" };
const names: Record<string, string> = {
  Enter: "↵",
  Backspace: "⌫",
  Escape: "Esc",
  ArrowUp: "↑",
  ArrowDown: "↓",
  ArrowLeft: "←",
  ArrowRight: "→",
};

export function label(key: Key) {
  const parts = key.split("-");
  const base = parts.pop()!;
  const order = mac ? ["Ctrl", "Alt", "Shift", "Mod"] : ["Mod", "Ctrl", "Alt", "Shift"];
  const mods = order.filter((m) => parts.includes(m)).map((m) => symbols[m]);
  return mods.join("") + (names[base] ?? (base.length === 1 ? base.toUpperCase() : base));
}

export function matches(key: Key, e: KeyboardEvent) {
  const parts = key.split("-");
  const base = parts.pop()!;
  const want = new Set(parts.map((p) => (p === "Mod" ? (mac ? "Meta" : "Ctrl") : p)));
  if (e.metaKey !== want.has("Meta")) return false;
  if (e.ctrlKey !== want.has("Ctrl")) return false;
  if (e.altKey !== want.has("Alt")) return false;
  if (e.shiftKey !== want.has("Shift")) return false;
  // Digits and punctuation by physical key: ⌥ and ⇧ change e.key on most layouts.
  if (/^\d$/.test(base)) return e.code === "Digit" + base || e.code === "Numpad" + base;
  const codes: Record<string, string> = {
    "[": "BracketLeft",
    "]": "BracketRight",
    ".": "Period",
    "/": "Slash",
  };
  if (codes[base]) return e.code === codes[base] || (!e.code && e.key === base);
  if (base.length === 1)
    return e.key.toLowerCase() === base || e.code === "Key" + base.toUpperCase();
  return e.key === base;
}

/** Edition switching avoids browser-reserved tab shortcuts on each platform. */
export const editionKey = (n: number) => (mac ? "Ctrl-" : "Alt-") + n;
