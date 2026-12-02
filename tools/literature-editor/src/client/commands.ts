import { type Command, editionKey, type Scope, matches } from "./keys.ts";
import { draft, active, range, all, app, composerOpen, edition } from "./state.ts";
import {
  primary,
  startNote,
  commit,
  closeComposer,
  startMove,
  reanchor,
  removeNote,
  removeHere,
  navigate,
  openComposer,
  select,
} from "./notes.ts";
import type { Note } from "../poem.ts";
import { kindOrder, setKind, composerUI } from "./composer.ts";
import { kinds, newPoem } from "../poem.ts";
import { suggestMeaning, suggestPerson } from "./suggest.ts";
import { undo, redo } from "@codemirror/commands";
import { details, input, k, el } from "./dom.ts";
import {
  toggleDetails,
  editionName,
  switchEdition,
  addEdition,
  removeEdition,
} from "./editions.ts";
import {
  fileLabel,
  saveFile,
  unsaved,
  openPoem,
  replace,
  download,
  previousStorage,
  restorePrevious,
} from "./files.ts";
import { speakerCommands } from "./speakers.ts";
import { figureCommands } from "./figure-editor.ts";
import { focusSubjects } from "./subjects.ts";
import { showCheatsheet } from "./cheatsheet.ts";
import { status } from "./status.ts";
import { createPalette } from "./palette.ts";
import { toggleLibrary } from "./library.ts";

export function commands(): Command[] {
  const p = draft();
  const a = active();
  const r = range();
  const noNotes = () => !all().length && "No notes yet.";
  const primaryLabel = !r.empty
    ? app.moving
      ? "Move note here"
      : "Add note to selection"
    : a
      ? "Edit note"
      : p
        ? "Resume unsaved note"
        : "Add note to word";
  return [
    {
      id: "note.primary",
      label: primaryLabel,
      group: "Note",
      keys: ["Mod-Enter"],
      scope: ["editor"],
      run: primary,
    },
    ...kindOrder.map((kind, i): Command => ({
      id: "note.add." + kind,
      label: "Add " + kinds[kind].toLowerCase() + " note",
      group: "Note",
      // The same keys as the kind chips: straight from the poem to that kind of note.
      keys: ["Alt-" + (i + 1)],
      scope: ["editor"],
      unavailable: () => app.moving && "Finish moving first",
      run: () => addKind(kind),
    })),
    {
      id: "note.save",
      label: "Save note",
      group: "Note",
      keys: ["Mod-Enter"],
      scope: ["composer"],
      unavailable: () => !composerOpen() && "Open a note first",
      run: commit,
    },
    {
      id: "note.close",
      label: "Close note",
      group: "Note",
      keys: ["Escape"],
      scope: ["composer"],
      unavailable: () => !composerOpen() && "No note open",
      run: () => closeComposer(),
    },
    ...kindOrder.map((kind, i): Command => ({
      id: "note.kind." + kind,
      label: "Make it a " + kinds[kind].toLowerCase() + " note",
      group: "Note",
      keys: ["Alt-" + (i + 1)],
      scope: ["composer"],
      unavailable: () => !composerOpen() && "Open a note first",
      run: () => setKind(kind),
    })),
    {
      id: "note.suggest",
      label: draft()?.kind === "person" ? "Suggest person" : "Suggest meaning",
      group: "Note",
      keys: ["Mod-g"],
      scope: ["composer"],
      unavailable: () =>
        (!composerOpen() && "Open a note first") ||
        (draft()?.kind === "general" && "Make it a meaning or person note first"),
      run: () => (draft()?.kind === "person" ? suggestPerson(true) : suggestMeaning(true)),
    },
    {
      id: "note.move",
      label: composerOpen() || !p ? "Move note to another phrase" : "Move note to selection",
      group: "Note",
      keys: ["Mod-Shift-Enter"],
      scope: ["composer", "editor"],
      unavailable: () => !draft() && "Open a note first",
      run: () => (composerOpen() ? startMove() : reanchor()),
    },
    {
      id: "note.remove",
      label: composerOpen() ? (p?.id ? "Remove note" : "Discard note") : "Remove note here",
      group: "Note",
      keys: ["Mod-Shift-Backspace"],
      scope: ["composer", "editor"],
      unavailable: () => !composerOpen() && !active() && !draft() && "No note here",
      run: () => (composerOpen() ? removeNote() : removeHere()),
    },
    {
      id: "note.next",
      label: "Next note",
      group: "Note",
      keys: ["Mod-]", "F8"],
      scope: ["global"],
      unavailable: noNotes,
      run: () => navigate(1),
    },
    {
      id: "note.prev",
      label: "Previous note",
      group: "Note",
      keys: ["Mod-[", "Shift-F8"],
      scope: ["global"],
      unavailable: noNotes,
      run: () => navigate(-1),
    },
    {
      id: "edit.undo",
      label: "Undo",
      group: "Edit",
      keys: ["Mod-z"],
      scope: [],
      run: () => {
        closeComposer();
        undo(app.view);
      },
    },
    {
      id: "edit.redo",
      label: "Redo",
      group: "Edit",
      keys: ["Mod-Shift-z"],
      scope: [],
      run: () => {
        closeComposer();
        redo(app.view);
      },
    },
    {
      id: "doc.details",
      label: details.hidden
        ? "Edit details: description, authors, reciters, who it's about, credits"
        : "Close details",
      group: "Poem",
      keys: ["Mod-."],
      scope: ["global"],
      run: () => toggleDetails(),
    },
    {
      id: "doc.about",
      label: "Set who the poem is about",
      group: "Poem",
      aliases: ["subjects", "about", "people"],
      run: focusSubjects,
    },
    {
      id: "doc.title",
      label: "Edit title",
      group: "Poem",
      run: () => input("title").select(),
    },
    ...app.poem.editions.map((_, i): Command => ({
      id: "edition." + i,
      label: "Switch to " + editionName(i),
      group: "Edition",
      keys: i < 9 ? [editionKey(i + 1)] : [],
      scope: ["global"],
      unavailable: () => i === app.index && "Already here",
      run: () => switchEdition(i),
    })),
    {
      id: "edition.add",
      label: "Add translation…",
      group: "Edition",
      run: () => {},
      ask: { placeholder: "Language tag, for example en", run: addEdition },
    },
    {
      id: "edition.remove",
      label: "Remove this translation",
      group: "Edition",
      unavailable: () => !app.index && "Switch to a translation first",
      confirm: () => "Remove the " + edition().language + " translation and its notes?",
      run: removeEdition,
    },
    {
      id: "file.save",
      label: app.source ? "Save " + fileLabel() : "Save to shared/literature…",
      group: "File",
      keys: ["Mod-s"],
      scope: ["global"],
      run: () => saveFile(),
    },
    {
      id: "file.saveAs",
      label: "Save as a new poem file…",
      group: "File",
      unavailable: () => app.source && "Already saved as " + fileLabel(),
      run: () => {},
      ask: {
        placeholder: "File name, for example madaris-ayat",
        run: (name) => saveFile(name.trim()),
      },
    },
    ...speakerCommands(),
    ...figureCommands(),
    {
      id: "file.quickOpen",
      label: "Open poem…",
      group: "File",
      keys: ["Mod-p"],
      scope: ["global"],
      run: quickOpen,
    },
    ...app.library.map((p): Command => ({
      id: "open." + p.id,
      label: p.title || p.id,
      group: "Poem file",
      confirm: () => unsaved() && "Discard unsaved changes to " + fileLabel() + "?",
      run: () => openPoem(p.id),
    })),
    {
      id: "view.library",
      label: "Show or hide poem list",
      group: "View",
      keys: ["Mod-b"],
      scope: ["global"],
      run: toggleLibrary,
    },
    {
      id: "file.new",
      label: "New poem",
      group: "File",
      confirm: () => unsaved() && "Discard unsaved changes to " + fileLabel() + "?",
      run: () => replace(newPoem(), "New poem. " + k("Mod-s") + " saves it to shared/literature."),
    },
    {
      id: "file.draft",
      label: "Download draft",
      group: "File",
      keys: ["Mod-Shift-s"],
      scope: ["global"],
      run: () => download(false),
    },
    {
      id: "file.download",
      label: "Download .poem.json",
      group: "File",
      run: () => download(true),
    },
    {
      id: "file.open",
      label: "Open draft or poem file from disk…",
      group: "File",
      keys: ["Mod-o"],
      scope: ["global"],
      run: () => input("file").click(),
    },
    {
      id: "file.restore",
      label: "Restore previous poem",
      group: "File",
      unavailable: () => !localStorage.getItem(previousStorage) && "Nothing to restore",
      run: restorePrevious,
    },
    {
      id: "help.keys",
      label: "Keyboard shortcuts",
      group: "Help",
      keys: ["Mod-/"],
      scope: ["global"],
      run: showCheatsheet,
    },
    {
      id: "help.palette",
      label: "Commands",
      group: "Help",
      keys: ["Mod-k"],
      palette: false,
      run: () => palette.open(),
    },
    {
      id: "focus.poem",
      label: "Back to the poem",
      group: "Help",
      keys: ["Escape"],
      scope: ["global"],
      palette: false,
      run: escape,
    },
  ];
}

/** Alt-1…3 in the poem: a note of that kind on the selection, or the word at the caret. */
function addKind(kind: Note["kind"]) {
  if (range().empty) {
    const word = app.view.state.wordAt(range().head);
    if (!word) return status("Select words to add a note.");
    select(word.from, word.to);
  }
  startNote(kind);
}

export function quickOpen() {
  palette.open((c) => c.group === "Poem file" || c.id === "file.new", "Open a poem…");
}

export function escape() {
  if (app.moving) {
    app.moving = false;
    status("Move cancelled.");
    if (draft()) openComposer();
    return;
  }
  if (!details.hidden) return toggleDetails(false);
  app.view.focus();
}

export function dispatch(e: KeyboardEvent, scope: Scope) {
  if (e.defaultPrevented || e.isComposing) return false;
  for (const c of commands()) {
    // Global shortcuts also fire from the poem and the note, ahead of CodeMirror's own keys.
    const scopes = c.scope ?? [];
    if (!(scopes.includes(scope) || scopes.includes("global"))) continue;
    if (!c.keys?.some((key) => matches(key, e))) continue;
    e.preventDefault();
    e.stopPropagation();
    const reason = c.unavailable?.();
    if (reason) {
      if (typeof reason === "string" && c.id !== "focus.poem") status(reason + ".");
    } else if (c.ask || c.confirm?.()) palette.start(c);
    else c.run();
    return true;
  }
  return false;
}

export const palette = createPalette({
  dialog: el("palette") as HTMLDialogElement,
  commands,
  closed: () => (composerOpen() ? composerUI()?.focus() : app.view.focus()),
});
