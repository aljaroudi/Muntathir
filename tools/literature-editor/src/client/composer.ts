import { StateEffect, StateField } from "@codemirror/state";
import { showTooltip, type EditorView } from "@codemirror/view";
import { combobox } from "./combobox.ts";
import { label } from "./keys.ts";
import type { Note } from "../poem.ts";

export type Kind = Note["kind"];
export type Draft = {
  id?: string;
  from: number;
  to: number;
  kind: Kind;
  body: string;
  person: string;
  dirty: boolean;
};
type Anchor = { from: number; to: number; open: boolean };

export const kindOrder: Kind[] = ["general", "meaning", "person"];
const kindNames: Record<Kind, string> = {
  general: "General",
  meaning: "Word meaning",
  person: "Person",
};

/** Where the draft note sits. `open` shows the composer; closed drafts render dashed. */
export const setAnchor = StateEffect.define<Anchor | null>();
export const anchor = StateField.define<Anchor | null>({
  create: () => null,
  update(value, tr) {
    for (const e of tr.effects) if (e.is(setAnchor)) value = e.value;
    if (value && tr.docChanged) {
      const from = tr.changes.mapPos(value.from, 1);
      value = { ...value, from, to: Math.max(from, tr.changes.mapPos(value.to, -1)) };
    }
    return value;
  },
});

export type ComposerHost = {
  draft(): Draft | undefined;
  people(): string[];
  aliases(name: string): string[];
  changed(): void;
  kindChanged(kind: Kind): void;
  /** A name was picked from the list: the name alone is a whole person note. */
  picked(): void;
  keydown(e: KeyboardEvent): void;
};

type Mounted = {
  /** `force` also rewrites the field that has focus, e.g. for a suggestion. */
  sync(force?: boolean): void;
  focus(field?: "body" | "person"): void;
  setKind(kind: Kind): void;
  busy(on: boolean): void;
};
let mounted: Mounted | null = null;
export const composerUI = () => mounted;

export function composerExtension(host: ComposerHost) {
  function create(view: EditorView) {
    const dom = document.createElement("div");
    dom.className = "composer";
    dom.setAttribute("role", "dialog");
    dom.setAttribute("aria-label", "Note");

    const phrase = document.createElement("q");
    phrase.dir = "auto";
    const chips = document.createElement("div");
    chips.className = "chips";
    chips.setAttribute("role", "radiogroup");
    chips.setAttribute("aria-label", "Kind");
    const chipButtons = kindOrder.map((kind, i) => {
      const b = document.createElement("button");
      b.type = "button";
      b.tabIndex = -1;
      b.className = "chip " + kind;
      b.setAttribute("role", "radio");
      b.innerHTML = `<span></span><kbd></kbd>`;
      b.querySelector("span")!.textContent = kindNames[kind];
      b.querySelector("kbd")!.textContent = label("Alt-" + (i + 1));
      b.onmousedown = (e) => e.preventDefault();
      b.onclick = () => setKind(kind);
      return b;
    });
    chips.append(...chipButtons);

    const person = combobox({
      multiple: true,
      placeholder: "People or verified Figures, separated by commas…",
      choices: host.people,
      aliases: host.aliases,
      onInput(value) {
        const d = host.draft();
        if (!d) return;
        d.person = value;
        d.dirty = true;
        host.changed();
        sync();
      },
      onPick: () => host.picked(),
    });
    person.root.classList.add("person-field");

    const body = document.createElement("textarea");
    Object.assign(body, { dir: "auto", rows: 2 });
    let busy = false;
    const placeholder = (kind?: Kind) =>
      busy
        ? "Suggesting a meaning…"
        : kind === "person"
          ? "Add a note (optional)…"
          : "Write the note…";
    body.setAttribute("aria-label", "Note text");
    const grow = () => {
      body.style.height = "auto";
      body.style.height = Math.min(body.scrollHeight + 2, 320) + "px";
    };
    body.addEventListener("input", () => {
      const d = host.draft();
      if (!d) return;
      d.body = body.value;
      d.dirty = true;
      host.changed();
      sync();
    });

    const hints = document.createElement("div");
    hints.className = "hints";

    dom.append(phrase, chips, person.root, body, hints);
    dom.addEventListener("keydown", (e) => {
      if (e.isComposing || e.defaultPrevented) return;
      if (e.key === "Tab" && !e.metaKey && !e.ctrlKey && !e.altKey) {
        // Keep Tab inside the note: person ⇄ text.
        e.preventDefault();
        const fields = [person.input, body].filter((f) => !f.closest("[hidden]"));
        const at = fields.indexOf(document.activeElement as HTMLTextAreaElement);
        fields[(at + (e.shiftKey ? -1 : 1) + fields.length) % fields.length]!.focus();
        return;
      }
      host.keydown(e);
    });

    function setKind(kind: Kind) {
      const d = host.draft();
      if (!d || d.kind === kind) return;
      d.kind = kind;
      // Retyping an empty new note isn't an edit worth keeping.
      d.dirty = d.dirty || Boolean(d.id || d.body.trim() || d.person.trim());
      host.changed();
      sync();
      if (kind === "person" && !d.person) person.input.focus();
      host.kindChanged(kind);
    }
    function sync(force = false) {
      const d = host.draft();
      if (!d) return;
      phrase.textContent = view.state.sliceDoc(d.from, d.to);
      chipButtons.forEach((b, i) =>
        b.setAttribute("aria-checked", String(kindOrder[i] === d.kind)),
      );
      person.root.hidden = d.kind !== "person";
      if (force || document.activeElement !== person.input) person.set(d.person);
      if (force || document.activeElement !== body) body.value = d.body;
      body.placeholder = placeholder(d.kind);
      grow();
      const keys: [string, string][] = [
        ["Mod-Enter", "save"],
        ...(d.kind !== "general" ? ([["Mod-g", "suggest"]] as [string, string][]) : []),
        ["Escape", d.dirty ? "keep draft" : "close"],
        ["Mod-Shift-Enter", "move"],
        ["Mod-Shift-Backspace", d.id ? "remove" : "discard"],
      ];
      hints.replaceChildren(
        ...keys.map(([key, text]) => {
          const span = document.createElement("span");
          span.innerHTML = "<kbd></kbd> ";
          span.querySelector("kbd")!.textContent = label(key);
          span.append(text);
          return span;
        }),
      );
    }
    const ui: Mounted = {
      sync,
      setKind,
      busy(on) {
        dom.classList.toggle("busy", on);
        busy = on;
        body.placeholder = placeholder(host.draft()?.kind);
        body.setAttribute("aria-busy", String(on));
      },
      focus(field) {
        const d = host.draft();
        const target =
          field === "person" || (!field && d?.kind === "person" && !d.person) ? person.input : body;
        target.focus();
        if (target === body) body.setSelectionRange(body.value.length, body.value.length);
      },
    };
    sync();
    return {
      dom,
      mount() {
        mounted = ui;
        requestAnimationFrame(() => ui.focus());
      },
      destroy() {
        if (mounted === ui) mounted = null;
      },
    };
  }
  return [
    anchor,
    showTooltip.compute([anchor], (state) => {
      const a = state.field(anchor);
      return a?.open ? { pos: a.from, end: a.to, above: false, create } : null;
    }),
  ];
}

export function setKind(kind: Kind) {
  mounted?.setKind(kind);
}
