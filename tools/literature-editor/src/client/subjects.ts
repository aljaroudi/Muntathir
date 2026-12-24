// Who the poem is about: a people field in the details panel (⌘.).

import { app, choices, aliases } from "./state.ts";
import { el } from "./dom.ts";
import { combobox } from "./combobox.ts";
import { resolvePerson } from "./notes.ts";
import { metadata, personName } from "./editions.ts";
import { speakerClass } from "./view.ts";
import { status } from "./status.ts";
import { save } from "./files.ts";

type Field = "subjectIDs" | "mentionedIDs";
const fields: Partial<Record<Field, ReturnType<typeof combobox>>> = {};

function visibleIDs(key: Field) {
  const { subjectIDs = [], mentionedIDs } = app.poem;
  return key === "subjectIDs" ? subjectIDs : mentionedIDs.filter((id) => !subjectIDs.includes(id));
}

function picker(key: Field) {
  if (fields[key]) return fields[key];
  const f = combobox({
    placeholder: "Add a person or Figure…",
    choices: () => {
      const taken = new Set(app.poem[key] ?? []);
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
      if (app.poem[key]?.includes(person.id))
        return status((personName(person.id) ?? value) + " is already listed.");
      if (!app.poem.mentionedIDs.includes(person.id)) app.poem.mentionedIDs.push(person.id);
      if (key === "subjectIDs") setSubjects([...(app.poem.subjectIDs ?? []), person.id]);
      metadata();
      save();
      status("Added " + (personName(person.id) ?? value) + ".");
    },
  });
  f.input.setAttribute(
    "aria-label",
    key === "subjectIDs" ? "Add who the poem is about" : "Add another person mentioned",
  );
  f.input.addEventListener("keydown", (e) => {
    const list = visibleIDs(key);
    if (e.key === "Backspace" && !f.input.value && list.length) {
      e.preventDefault();
      removePerson(key, list.at(-1)!);
    }
  });
  return (fields[key] = f);
}

function setSubjects(ids: string[]) {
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
}

function removePerson(key: Field, id: string) {
  const ids = (app.poem[key] ?? []).filter((x) => x !== id);
  if (key === "subjectIDs") setSubjects(ids);
  else app.poem.mentionedIDs = ids;
  renderSubjects();
  save();
  status("Removed " + (personName(id) ?? id) + ".");
  picker(key).input.focus();
}

export function renderSubjects() {
  renderField("subjectIDs", el("subjects"));
  renderField("mentionedIDs", el("mentions"));
}

function renderField(key: Field, box: HTMLElement) {
  const f = picker(key);
  const chips = visibleIDs(key).map((id) => {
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
    remove.onclick = () => removePerson(key, id);
    chip.append(label, remove);
    return chip;
  });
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
  picker("subjectIDs").input.focus();
}
