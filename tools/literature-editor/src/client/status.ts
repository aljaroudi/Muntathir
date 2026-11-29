import { createRail } from "./rail.ts";
import { markLibrary } from "./library.ts";
import { el, k } from "./dom.ts";
import { noteClass, speakerLabel, rtl } from "./view.ts";
import { app, all, active, draft, range, composerOpen, parts, edition } from "./state.ts";
import { personName, editionName } from "./editions.ts";
import { inspect, overlap } from "./notes.ts";
import { ordered, voiceAt } from "./document.ts";
import { kinds } from "../poem.ts";
import { fileLabel, unsaved } from "./files.ts";

export const rail = createRail(el("rail"), {
  className: noteClass,
  phrase: (m) => app.view.state.sliceDoc(m.from, m.to),
  person: personName,
  open: inspect,
});

export function renderRail() {
  rail.render(ordered(all()));
  rail.active(active()?.id);
}

export let toast: ReturnType<typeof setTimeout> | undefined;

export function status(message: string) {
  const hint = el("hint");
  hint.textContent = message;
  hint.classList.add("toast");
  clearTimeout(toast);
  toast = setTimeout(() => {
    hint.classList.remove("toast");
    toast = undefined;
    refreshStatus();
  }, 4500);
}

export function hints(): [string, string][] {
  const p = draft();
  const a = active();
  const r = range();
  if (app.moving)
    return [
      ["Mod-Enter", "move note here"],
      ["Escape", "cancel"],
    ];
  if (composerOpen())
    return [
      ["Mod-Enter", "save"],
      ["Escape", "close"],
    ];
  if (!r.empty)
    return overlap()
      ? [["Mod-Enter", "select the noted phrase"]]
      : [
          ["Mod-Enter", "add note"],
          ["Mod-k", "more"],
        ];
  if (a)
    return [
      ["Mod-Enter", "edit note"],
      ["Mod-Shift-Backspace", "remove"],
      ["Mod-]", "next"],
    ];
  if (p)
    return [
      ["Mod-Enter", "resume unsaved note"],
      ["Mod-]", "next note"],
    ];
  return [
    ["Mod-Enter", "note this word"],
    ["Mod-k", "commands"],
    ["Mod-/", "shortcuts"],
  ];
}

export function refreshStatus() {
  rail.active(active()?.id);
  if (!toast)
    el("hint").replaceChildren(
      ...hints().map(([key, text]) => {
        const span = document.createElement("span");
        span.append(
          Object.assign(document.createElement("kbd"), { textContent: k(key) }),
          " " + text,
        );
        return span;
      }),
    );
  const list = ordered(all());
  const a = active();
  const at = a ? list.findIndex((m) => m.id === a.id) : -1;
  const voice = voiceAt(parts(), range().head);
  el("position").textContent =
    (at >= 0
      ? "Note " + (at + 1) + " of " + list.length + " · " + kinds[a!.note.kind]
      : list.length + (list.length === 1 ? " note" : " notes")) +
    (voice ? " · " + speakerLabel(voice.personID, voice.addresseeID) : "");
  el("meta").textContent =
    editionName(app.index) +
    " · " +
    (rtl(edition().language) ? "RTL" : "LTR") +
    " · " +
    fileLabel() +
    (!app.saved
      ? " · Not backed up — download a draft"
      : unsaved()
        ? " · Unsaved — " + k("Mod-s") + " to save"
        : app.source
          ? " · Saved"
          : "");
  el("meta").classList.toggle("warn", !app.saved);
  markLibrary();
  document.title =
    (unsaved() ? "● " : "") + (app.poem.title || fileLabel()) + " — Literature editor";
}
