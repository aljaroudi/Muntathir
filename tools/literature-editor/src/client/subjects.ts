// Who the poem is about: a people field in the details panel (⌘.).

import { app, choices, aliases } from "./state.ts";
import { el } from "./dom.ts";
import { combobox } from "./combobox.ts";
import { resolvePerson } from "./notes.ts";
import { personName } from "./editions.ts";
import { speakerClass } from "./view.ts";
import { status } from "./status.ts";
import { save } from "./files.ts";

let field: ReturnType<typeof combobox> | undefined;

/** The add-a-person input, made once and kept across renders so it keeps focus. */
function picker() {
  if (field) return field;
  const f = combobox({
    placeholder: "Add a person or Figure…",
    choices: () => {
      const taken = new Set(app.poem.subjectIDs ?? []);
      return [...choices.entries()].filter(([, p]) => !taken.has(p.id)).map(([name]) => name);
    },
    aliases: (name) => aliases.get(name) ?? [],
    onInput: () => {},
    onPick: () => {
      const value = f.input.value.trim();
      if (!value) return;
      const person = resolvePerson(value);
      if (typeof person === "string") return status(person);
      f.set("");
      if ((app.poem.subjectIDs ?? []).includes(person.id))
        return status((personName(person.id) ?? value) + " is already listed.");
      setSubjects([...(app.poem.subjectIDs ?? []), person.id]);
      status("About " + (personName(person.id) ?? value) + ".");
    },
  });
  f.input.setAttribute("aria-label", "Add who the poem is about");
  f.input.addEventListener("keydown", (e) => {
    const list = app.poem.subjectIDs ?? [];
    if (e.key === "Backspace" && !f.input.value && list.length) {
      e.preventDefault();
      removeSubject(list.at(-1)!);
    }
  });
  return (field = f);
}

export function setSubjects(ids: string[]) {
  if (!ids.length) delete app.poem.subjectIDs;
  else if (app.poem.subjectIDs) app.poem.subjectIDs = ids;
  else {
    // Keep the list with the poem's credits in the file, ahead of the people and long editions.
    const { id, title, authors, reciters, ...rest } = app.poem;
    app.poem = {
      id,
      title,
      authors,
      ...(reciters ? { reciters } : {}),
      subjectIDs: ids,
      ...rest,
    };
  }
  renderSubjects();
  save();
}

function removeSubject(id: string) {
  setSubjects((app.poem.subjectIDs ?? []).filter((x) => x !== id));
  status("Removed " + (personName(id) ?? id) + ".");
  picker().input.focus();
}

export function renderSubjects() {
  const f = picker();
  const chips = (app.poem.subjectIDs ?? []).map((id) => {
    const name = personName(id) ?? id;
    const chip = document.createElement("span");
    chip.className = "person-chip " + speakerClass(id);
    chip.dir = "auto";
    const label = document.createElement("span");
    label.textContent = name;
    const remove = document.createElement("button");
    remove.type = "button";
    remove.tabIndex = -1;
    remove.textContent = "×";
    remove.title = "Remove " + name;
    remove.setAttribute("aria-label", "Remove " + name);
    remove.onmousedown = (e) => e.preventDefault();
    remove.onclick = () => removeSubject(id);
    chip.append(label, remove);
    return chip;
  });
  const box = el("subjects");
  // Swap only the chips: moving the input would take its focus away mid-typing.
  if (f.root.parentElement !== box) box.replaceChildren(f.root);
  box.querySelectorAll(".person-chip").forEach((chip) => chip.remove());
  f.root.before(...chips);
  box.onmousedown = (e) => {
    if (e.target === box) {
      e.preventDefault();
      f.input.focus();
    }
  };
}

/** Opens the details panel on the About field. */
export function focusSubjects() {
  el("details").hidden = false;
  picker().input.focus();
}
