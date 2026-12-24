import {
  cheatsheet,
  el,
  input,
  category,
  authors,
  description,
  reciters,
  details,
  k,
} from "./dom.ts";
import { app, edition, empty, unsaved } from "./state.ts";
import { figureEditorOpen, loadFigures as fetchFigures } from "./figure-editor.ts";
import { matches } from "./keys.ts";
import { palette, dispatch, quickOpen } from "./commands.ts";
import { credits, metadata, toggleDetails } from "./editions.ts";
import { save, replace, refreshLibrary, storage, load, openPoem, fileLabel } from "./files.ts";
import { direction, attributes } from "./view.ts";
import { refreshStatus, status } from "./status.ts";
import { parseReciters, newPoem } from "../poem.ts";

async function loadFigures() {
  try {
    await fetchFigures();
  } catch {
    queueMicrotask(() => status("Figures unavailable. You can still write and save a draft."));
  }
}

cheatsheet.addEventListener("close", () => app.view.focus());

document.addEventListener("keydown", (e) => {
  if (e.isComposing || figureEditorOpen()) return;
  if (matches("Mod-k", e)) {
    e.preventDefault();
    if (palette.isOpen) palette.close();
    else {
      cheatsheet.open && cheatsheet.close();
      palette.open();
    }
    return;
  }
  if (palette.isOpen || cheatsheet.open) return;
  dispatch(e, "global");
});

for (const [id, key] of credits)
  el(id).oninput = () => {
    edition()[key] = input(id).value;
    save();
  };

el("lang").onchange = () => {
  app.view.dispatch({ effects: direction.reconfigure(attributes()) });
  metadata();
  refreshStatus();
};

input("title").oninput = () => {
  app.poem.title = input("title").value;
  save();
};

input("title").onkeydown = (e) => {
  if (e.key === "Enter" || e.key === "ArrowDown") {
    e.preventDefault();
    app.view.focus();
  }
};

category.onchange = () => {
  app.poem.category = category.value === "madh" ? "madh" : "ritha";
  save();
};

authors.oninput = () => {
  app.poem.authors = authors.value
    .split("\n")
    .map((s) => s.trim())
    .filter(Boolean);
  save();
};

description.oninput = () => {
  const text = description.value.trim() || undefined;
  const e = edition();
  if (!text) delete e.description;
  else if ("description" in e) e.description = text;
  else {
    // Keep the description with the credits in the file, ahead of the long runs and notes.
    const { language, source, translator, ...rest } = e;
    app.poem.editions[app.index] = { language, source, translator, description: text, ...rest };
  }
  save();
};

reciters.oninput = () => {
  const list = parseReciters(reciters.value);
  // Leave the field out of files that have no reciters.
  if (!list.length) delete app.poem.reciters;
  else if (app.poem.reciters) app.poem.reciters = list;
  else {
    // Keep the list next to the authors in the file, not after the long editions.
    const { id, title, authors, ...rest } = app.poem;
    app.poem = { id, title, authors, reciters: list, ...rest };
  }
  save();
};

details.addEventListener("keydown", (e) => {
  const target = e.target as HTMLElement;
  if (e.key === "Enter" && !target.matches("textarea, select") && !target.closest(".combo")) {
    e.preventDefault();
    toggleDetails(false);
  }
});

el("commands").onclick = () => palette.open();

input("file").onchange = async () => {
  try {
    const file = input("file").files?.[0];
    if (file) replace(JSON.parse(await file.text()), "Opened " + file.name);
  } catch (e) {
    status(e instanceof Error ? e.message : String(e));
  } finally {
    input("file").value = "";
  }
};

el("shortcut").textContent = k("Mod-k");

el("rail").querySelector(".empty")!.textContent =
  "No notes yet. Select words and press " + k("Mod-Enter") + ".";

await loadFigures();
await refreshLibrary();

const restored = localStorage.getItem(storage);

try {
  load(restored ? JSON.parse(restored) : newPoem());
} catch {
  load(newPoem());
  status("The saved draft could not be restored. Open a downloaded draft to recover it.");
}

app.view.focus();

// First visit: start from the poems the apps already ship.
if (!app.source && empty() && app.library.length) quickOpen();

// Pick up changes made on disk (git checkout, another editor) unless there are local edits.
if (app.source && !unsaved()) {
  const response = await fetch("/api/poems/" + app.source).catch(() => undefined);
  if (response?.ok && JSON.stringify(await response.json()) !== app.baseline)
    openPoem(app.source, fileLabel() + " changed on disk. Reloaded it.");
}
