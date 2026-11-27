import { app } from "./state.ts";
import { byAuthor } from "./grouping.ts";
import { el } from "./dom.ts";
import { fileLabel, openPoem, unsaved } from "./files.ts";

const hidden = "literature-editor-library-hidden";

const buttons = () => [...el("library").querySelectorAll("button")];

export function renderLibrary() {
  const nav = el("library");
  const groups = byAuthor(app.library);
  if (!groups.length) {
    nav.replaceChildren(
      Object.assign(document.createElement("p"), {
        className: "empty",
        textContent: "No poems in shared/literature yet.",
      }),
    );
    return;
  }
  nav.replaceChildren(
    ...groups.flatMap(([name, poems]) => {
      const heading = Object.assign(document.createElement("h2"), {
        textContent: name || "Unknown author",
        dir: "auto",
      });
      const list = document.createElement("ul");
      list.append(
        ...poems.map((p) => {
          const item = document.createElement("li");
          const button = Object.assign(document.createElement("button"), {
            textContent: p.title || p.id,
            title: p.id + ".poem.json",
            dir: "auto",
            tabIndex: -1,
          });
          button.dataset.id = p.id;
          button.onclick = () => open(p.id);
          item.append(button);
          return item;
        }),
      );
      return [heading, list];
    }),
  );
  markLibrary();
}

function open(id: string) {
  if (id === app.source) return app.view.focus();
  if (unsaved() && !confirm("Discard unsaved changes to " + fileLabel() + "?")) return;
  openPoem(id);
}

/** Highlights the open poem and whether it has unsaved changes. */
export function markLibrary() {
  if (!app.poem) return;
  const dirty = unsaved();
  for (const b of buttons()) {
    const current = b.dataset.id === app.source;
    b.setAttribute("aria-current", String(current));
    b.classList.toggle("unsaved", current && dirty);
    b.tabIndex = current || (!app.source && b === buttons()[0]) ? 0 : -1;
  }
}

el("library").addEventListener("keydown", (e) => {
  const all = buttons();
  const at = all.indexOf(document.activeElement as HTMLButtonElement);
  const step = { ArrowDown: 1, ArrowUp: -1 }[e.key];
  if (at < 0) return;
  if (step) {
    e.preventDefault();
    all[Math.min(all.length - 1, Math.max(0, at + step))]!.focus();
  } else if (e.key === "Home" || e.key === "End") {
    e.preventDefault();
    all[e.key === "Home" ? 0 : all.length - 1]!.focus();
  }
});

export function toggleLibrary() {
  const hide = !document.body.classList.contains("no-library");
  document.body.classList.toggle("no-library", hide);
  try {
    localStorage.setItem(hidden, hide ? "1" : "");
  } catch {}
  if (!hide) (el("library").querySelector('[tabindex="0"]') as HTMLElement | null)?.focus();
  else app.view.focus();
}

try {
  document.body.classList.toggle("no-library", Boolean(localStorage.getItem(hidden)));
} catch {}
