import { rank } from "./fuzzy.ts";

let serial = 0;

export const separator = "، ";
/** The names in a comma-separated field. */
export const names = (value: string) =>
  value
    .split(/[,،]/)
    .map((s) => s.trim())
    .filter(Boolean);

/** A text field with a keyboard-driven suggestion list. Free text is allowed. */
export function combobox(options: {
  placeholder: string;
  choices: () => string[];
  aliases?: (choice: string) => string[];
  onInput: (value: string) => void;
  onPick: () => void;
  /** Several choices, separated by commas: the list completes the last one. */
  multiple?: boolean;
}) {
  const id = "combo-" + ++serial;
  const root = document.createElement("div");
  root.className = "combo";
  const input = document.createElement("input");
  Object.assign(input, { dir: "auto", placeholder: options.placeholder, autocomplete: "off" });
  input.setAttribute("role", "combobox");
  input.setAttribute("aria-autocomplete", "list");
  input.setAttribute("aria-controls", id);
  input.setAttribute("aria-expanded", "false");
  const list = document.createElement("ul");
  list.id = id;
  list.setAttribute("role", "listbox");
  list.hidden = true;
  root.append(input, list);
  let items: string[] = [];
  let active = -1;

  function render() {
    const { head, query } = split();
    const taken = new Set(names(head));
    const choices = options.choices().filter((c) => !taken.has(c));
    items = rank(choices, query, (s) => s, options.aliases).slice(0, 8);
    if (items.length === 1 && items[0] === query.trim()) items = [];
    active = items.length && query.trim() ? 0 : -1;
    list.replaceChildren(
      ...items.map((text, i) => {
        const li = document.createElement("li");
        li.id = id + "-" + i;
        li.setAttribute("role", "option");
        li.dir = "auto";
        li.textContent = text;
        li.onmousedown = (e) => {
          e.preventDefault();
          pick(i);
        };
        return li;
      }),
    );
    show(items.length > 0);
    highlight();
  }
  function show(open: boolean) {
    list.hidden = !open;
    input.setAttribute("aria-expanded", String(open));
  }
  function highlight() {
    [...list.children].forEach((li, i) => {
      li.classList.toggle("current", i === active);
      li.setAttribute("aria-selected", String(i === active));
    });
    if (active >= 0) {
      input.setAttribute("aria-activedescendant", id + "-" + active);
      list.children[active]?.scrollIntoView({ block: "nearest" });
    } else input.removeAttribute("aria-activedescendant");
  }
  /** What's before the name being typed, and the name being typed. */
  function split() {
    if (!options.multiple) return { head: "", query: input.value };
    const at = Math.max(input.value.lastIndexOf(","), input.value.lastIndexOf("،")) + 1;
    return { head: input.value.slice(0, at), query: input.value.slice(at) };
  }
  /** Tab picks and leaves room for another name; Enter picks and is done. */
  function pick(i: number, more = false) {
    const { head } = split();
    input.value = (head ? head.trimEnd() + " " : "") + items[i]! + (more ? separator : "");
    options.onInput(input.value);
    show(false);
    if (more) render();
    else options.onPick();
  }
  input.addEventListener("input", () => {
    options.onInput(input.value);
    render();
  });
  input.addEventListener("focus", render);
  input.addEventListener("blur", () => show(false));
  input.addEventListener("keydown", (e) => {
    if (e.isComposing || e.metaKey || e.ctrlKey) return;
    const open = !list.hidden;
    if (e.key === "ArrowDown" || e.key === "ArrowUp") {
      e.preventDefault();
      if (!open) return render();
      const n = items.length;
      active = (active + (e.key === "ArrowUp" ? -1 : 1) + n + 1) % (n + 1);
      if (active === n) active = -1;
      highlight();
    } else if (e.key === "Enter") {
      e.preventDefault();
      if (open && active >= 0) pick(active);
      else {
        show(false);
        options.onPick();
      }
    } else if (e.key === "Tab" && !e.shiftKey && open && active >= 0) {
      e.preventDefault();
      pick(active, options.multiple);
    } else if (e.key === "Escape" && open) {
      e.preventDefault();
      e.stopPropagation();
      show(false);
    }
  });
  return {
    root,
    input,
    set(value: string) {
      input.value = value;
    },
  };
}
