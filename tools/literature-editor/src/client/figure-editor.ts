import { editDates } from "./figure-dates.ts";
import { app, parts, range, active, type Figure } from "./state.ts";
import { el, k } from "./dom.ts";
import { matches, type Command } from "./keys.ts";
import { metadata } from "./editions.ts";
import { refreshStatus, status } from "./status.ts";
import { renameFigures } from "./view.ts";
import { voiceAt } from "./document.ts";
import { searchNames, needsReview } from "./figures.ts";
import { palette } from "./commands.ts";

const dialog = el("figureEditor") as HTMLDialogElement;
const form = dialog.querySelector("form")!;
const error = dialog.querySelector<HTMLElement>(".error")!;
const languagesBox = dialog.querySelector<HTMLElement>(".languages")!;
const idInput = form.elements.namedItem("id") as HTMLInputElement;
const groupSelect = form.elements.namedItem("group") as HTMLSelectElement;
const genderSelect = form.elements.namedItem("gender") as HTMLSelectElement;
const verifiedBox = form.elements.namedItem("verified") as HTMLInputElement;

/** Name kinds: one string each, then lists, one per line in the form. */
const single = ["name", "full_name"] as const;
const lists = ["title", "laqab", "kunya", "nisba", "surname", "nickname"] as const;
const kindLabels: Record<string, string> = {
  name: "Personal name",
  full_name: "Recorded full name",
  title: "Titles",
  laqab: "Laqabs",
  kunya: "Kunyas",
  nisba: "Nisbas",
  surname: "Surnames",
  nickname: "Nicknames",
};
const texts = ["birth", "death", "notes", "lineage_name"] as const;
const textLabels = {
  birth: "Birth place",
  death: "Death place",
  lineage_name: "Lineage name · only if different",
};

let sources: Parameters<typeof editDates>[1] = [];
let readDates: (target: Figure) => void;
let original: Figure | undefined;
let isNew = false;
let idEdited = false;
let baseline = "";

export async function loadFigures() {
  const data = await (await fetch("/figures.json")).json();
  sources = data.sources;
  app.allFigures = data.people;
  app.groups = data.browser_groups;
  app.figures = app.allFigures.filter((p) => p.verified);
  app.verified = new Set(app.figures.map((p) => p.id));
}

export const figureName = (f: Figure) => f.display_names.ar ?? f.display_names.en ?? f.id;

const slug = (s: string) =>
  s
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "");

function languageName(tag: string) {
  try {
    return new Intl.DisplayNames(["en"], { type: "language" }).of(tag) ?? tag;
  } catch {
    return tag;
  }
}

function field(label: string, control: HTMLElement, wide = false) {
  const wrap = document.createElement("label");
  wrap.className = "field" + (wide ? " wide" : "");
  const name = document.createElement("span");
  name.className = "name";
  name.textContent = label;
  wrap.append(name, control);
  return wrap;
}

function control(lang: string, key: string, value: string, multiline: boolean) {
  const c = document.createElement(multiline ? "textarea" : "input");
  c.dataset.lang = lang;
  c.dataset.key = key;
  c.dir = "auto";
  c.lang = lang;
  c.value = value;
  if (c instanceof HTMLTextAreaElement) c.rows = Math.max(1, Math.min(6, value.split("\n").length));
  return c;
}

function addLanguage(lang: string, f?: Figure) {
  const names = f?.names?.[lang] ?? {};
  const set = document.createElement("fieldset");
  set.className = "group";
  set.dataset.lang = lang;
  const legend = document.createElement("legend");
  legend.textContent = languageName(lang);
  const small = document.createElement("small");
  small.textContent = lang;
  legend.append(small);
  const display = control(lang, "display_name", f?.display_names[lang] ?? "", false);
  if (lang === "en")
    display.addEventListener("input", () => {
      if (isNew && !idEdited) idInput.value = slug(display.value);
    });
  const extra = document.createElement("details");
  const summary = document.createElement("summary");
  summary.textContent = "Titles, laqabs and other names · one per line";
  const grid = document.createElement("div");
  grid.className = "group";
  extra.append(summary, grid);
  set.append(
    legend,
    field("Display name", display, true),
    ...single.map((kind) =>
      field(kindLabels[kind]!, control(lang, kind, String(names[kind] ?? ""), false)),
    ),
    field(
      textLabels.lineage_name,
      control(lang, "lineage_name", f?.lineage_name?.[lang] ?? "", false),
      true,
    ),
    extra,
  );
  grid.append(
    ...lists.map((kind) =>
      field(kindLabels[kind]!, control(lang, kind, [names[kind] ?? []].flat().join("\n"), true)),
    ),
  );
  set.append(field("Notes", control(lang, "notes", f?.notes?.[lang] ?? "", true), true));
  for (const key of ["birth", "death"] as const) {
    el(key + "Places").append(
      field(
        textLabels[key] + " · " + lang,
        control(lang, key, f?.[key]?.place?.[lang] ?? "", false),
      ),
    );
  }
  languagesBox.append(set);
}

/** Opens the editor on a Figure, or on a blank one. */
export function editFigure(f?: Figure) {
  original = f;
  isNew = !f;
  idEdited = false;
  error.hidden = true;
  const title = dialog.querySelector("h2")!;
  // <bdi> keeps an Arabic name from reordering the English around it.
  if (f)
    title.replaceChildren(
      "Edit ",
      Object.assign(document.createElement("bdi"), { textContent: figureName(f) }),
    );
  else title.textContent = "New figure";
  idInput.value = f?.id ?? "";
  idInput.readOnly = !isNew;
  genderSelect.value = f?.gender ?? "";
  verifiedBox.checked = f?.verified === true;
  groupSelect.replaceChildren(
    ...app.groups.map((g) =>
      Object.assign(document.createElement("option"), { value: g.id, textContent: g.id }),
    ),
  );
  groupSelect.value =
    (f && app.groups.find((g) => g.figure_ids.includes(f.id))?.id) || app.groups.at(-1)?.id || "";
  readDates = editDates(f, sources);
  const langs = new Set(["ar", "en"]);
  for (const map of [
    f?.display_names,
    f?.names,
    f?.birth?.place,
    f?.death?.place,
    f?.lineage_name,
    f?.notes,
  ])
    for (const lang of Object.keys(map ?? {})) langs.add(lang);
  languagesBox.replaceChildren();
  for (const lang of langs) addLanguage(lang, f);
  el("figureHint").textContent = k("Mod-s") + " to save · Esc to close";
  baseline = JSON.stringify(collect());
  dialog.showModal();
  (isNew
    ? (languagesBox.querySelector("[data-key=display_name]") as HTMLElement)
    : groupSelect
  ).focus();
}

/** The person as the form has it: retain any fields the form does not edit. */
function collect(): Figure {
  const id = idInput.value.trim();
  const person: Figure = original
    ? structuredClone(original)
    : { id, display_names: {}, names: {}, birth: { dates: [] }, death: { dates: [] } };
  person.id = id;
  person.gender = genderSelect.value;
  readDates(person);
  const value = (lang: string, key: string) =>
    (
      form.querySelector<HTMLInputElement>(`[data-lang="${lang}"][data-key="${key}"]`)?.value ?? ""
    ).trim();
  const langs = [...languagesBox.querySelectorAll<HTMLElement>("fieldset")].map(
    (s) => s.dataset.lang!,
  );

  // Rebuild each map in its original key order, with new languages and kinds after.
  const ordered = (old: Record<string, unknown> | undefined, keys: readonly string[]) => [
    ...new Set([...Object.keys(old ?? {}), ...keys]),
  ];
  const display: Record<string, string> = {};
  for (const lang of ordered(person.display_names, langs)) {
    const v = langs.includes(lang) ? value(lang, "display_name") : person.display_names[lang];
    if (v) display[lang] = v;
  }
  person.display_names = display;

  const names: NonNullable<Figure["names"]> = {};
  for (const lang of ordered(person.names, langs)) {
    if (!langs.includes(lang)) {
      names[lang] = person.names![lang]!;
      continue;
    }
    const byKind: Record<string, string | string[]> = {};
    for (const kind of ordered(person.names?.[lang], [...lists, ...single])) {
      const v = value(lang, kind);
      if (!v) continue;
      byKind[kind] = (single as readonly string[]).includes(kind)
        ? v
        : v
            .split("\n")
            .map((s) => s.trim())
            .filter(Boolean);
    }
    if (Object.keys(byKind).length) names[lang] = byKind;
  }
  person.names = names;

  for (const key of texts) {
    const map: Record<string, string> = {};
    const old = key === "birth" || key === "death" ? person[key]?.place : person[key];
    for (const lang of ordered(old, langs)) {
      const v = langs.includes(lang) ? value(lang, key) : old![lang];
      if (v) map[lang] = v;
    }
    if (key === "birth" || key === "death") {
      if (Object.keys(map).length) person[key]!.place = map;
      else delete person[key]!.place;
    } else if (Object.keys(map).length) person[key] = map;
    else delete person[key];
  }
  if (verifiedBox.checked) person.verified = true;
  else delete person.verified;
  return person;
}

async function save() {
  if (!form.reportValidity()) return;
  const person = collect();
  if (!person.id) return showError("Enter an ID.");
  const response = await fetch("/api/figures/" + encodeURIComponent(person.id), {
    method: "PUT",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ person, group: groupSelect.value, isNew }),
  }).catch(() => undefined);
  if (!response) return showError("The editor server isn't reachable.");
  const body = await response.json().catch(() => ({}));
  if (!response.ok) return showError(body.error ?? "Couldn't save the figure.");
  baseline = JSON.stringify(person);
  dialog.close();
  await loadFigures();
  metadata();
  app.view.dispatch({ effects: renameFigures.of(null) });
  refreshStatus();
  status(
    "Saved " +
      figureName(person) +
      " to shared/figures/figures.json" +
      (person.verified ? "." : ". It's unverified, so poems can't link it yet."),
  );
}

function showError(message: string) {
  error.textContent = message;
  error.hidden = false;
}

const dirty = () => JSON.stringify(collect()) !== baseline;

idInput.addEventListener("input", () => (idEdited = true));
form.addEventListener("submit", (e) => {
  e.preventDefault();
  save();
});
function cancel() {
  if (!dirty() || confirm("Discard changes to this figure?")) dialog.close();
}
el("figureCancel").onclick = cancel;
el("figureAddLanguage").onclick = () => {
  const tag = prompt("Language tag, for example fa or ar-Latn")?.trim();
  if (!tag) return;
  let lang: string;
  try {
    lang = Intl.getCanonicalLocales(tag)[0]!;
  } catch {
    return showError("“" + tag + "” isn't a language tag.");
  }
  if (!languagesBox.querySelector(`fieldset[data-lang="${lang}"]`)) addLanguage(lang);
  languagesBox
    .querySelector<HTMLElement>(`[data-lang="${lang}"][data-key="display_name"]`)!
    .focus();
};
dialog.addEventListener("keydown", (e) => {
  if (e.isComposing) return;
  if (matches("Mod-s", e) || matches("Mod-Enter", e)) {
    e.preventDefault();
    e.stopPropagation();
    save();
  }
});
dialog.addEventListener("cancel", (e) => {
  e.preventDefault();
  cancel();
});
dialog.addEventListener("close", () => app.view.focus());

export const figureEditorOpen = () => dialog.open;

/** The Figure the caret's speaker part or person note is about. */
function figureHere() {
  const voice = voiceAt(parts(), range().head);
  const ids = [voice?.personID, voice?.addresseeID, ...(active()?.note.personIDs ?? [])];
  for (const id of ids) {
    const figureID = app.poem.people.find((p) => p.id === id)?.figureID;
    const f = figureID && app.allFigures.find((f) => f.id === figureID);
    if (f) return f;
  }
}

export function figureCommands(): Command[] {
  return [
    {
      id: "figure.edit",
      label: "Edit figure…",
      group: "Figure",
      aliases: ["figures", "people", "names"],
      run: () =>
        palette.open((c) => c.group === "Figure" && c.id !== "figure.edit", "Which figure?"),
    },
    {
      id: "figure.review",
      label: "Review figure dates…",
      group: "Figure",
      run: () => {
        const pending = new Set(
          app.allFigures.filter(needsReview).map((f) => "figure.edit." + f.id),
        );
        palette.open((c) => pending.has(c.id), "Disputed, unreviewed or missing citations");
      },
    },
    {
      id: "figure.here",
      label: "Edit the Figure here",
      group: "Figure",
      unavailable: () => !figureHere() && "No linked Figure at the caret",
      run: () => editFigure(figureHere()),
    },
    {
      id: "figure.new",
      label: "New figure…",
      group: "Figure",
      run: () => editFigure(),
    },
    ...app.allFigures.map((f): Command => ({
      id: "figure.edit." + f.id,
      label: figureName(f) + (f.verified ? "" : " · unverified"),
      aliases: [f.id, ...searchNames(f)],
      group: "Figure",
      run: () => editFigure(f),
    })),
  ];
}
