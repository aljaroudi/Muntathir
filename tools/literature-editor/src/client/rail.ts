import type { Mark } from "./document.ts";
import type { Note } from "../poem.ts";

const kindNames = { general: "Note", meaning: "Word meaning", person: "Person" } as const;

/** Read-only overview of every note, following the caret. */
export function createRail(
  root: HTMLElement,
  options: {
    className: (note: Note) => string;
    phrase: (m: Mark) => string;
    person: (id?: string) => string | undefined;
    open: (id: string) => void;
  },
) {
  const list = root.querySelector("ol")!;
  const empty = root.querySelector<HTMLElement>(".empty")!;
  let cards = new Map<string, HTMLElement>();
  let current: string | undefined;
  return {
    render(marks: Mark[]) {
      cards = new Map();
      list.replaceChildren(
        ...marks.map((m, i) => {
          const li = document.createElement("li");
          li.className = "card " + options.className(m.note);
          li.dataset.note = m.id;
          const head = document.createElement("div");
          head.className = "card-head";
          head.innerHTML = `<span class="n"></span><span class="kind"></span>`;
          head.querySelector(".n")!.textContent = String(i + 1);
          head.querySelector(".kind")!.textContent =
            m.note.kind === "person"
              ? (m.note.personIDs ?? []).map((id) => options.person(id) ?? id).join("، ") ||
                kindNames.person
              : kindNames[m.note.kind];
          const q = document.createElement("q");
          q.dir = "auto";
          q.textContent = options.phrase(m);
          const p = document.createElement("p");
          p.dir = "auto";
          p.textContent = m.note.body;
          li.append(head, q, ...(m.note.body ? [p] : []));
          li.onclick = () => options.open(m.id);
          cards.set(m.id, li);
          return li;
        }),
      );
      empty.hidden = marks.length > 0;
      const keep = current;
      current = undefined;
      this.active(keep);
    },
    active(id?: string) {
      if (id === current) return;
      if (current) cards.get(current)?.classList.remove("active");
      current = id;
      const card = id ? cards.get(id) : undefined;
      card?.classList.add("active");
      card?.scrollIntoView({ block: "nearest" });
    },
  };
}
