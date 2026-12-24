import type { Figure, FigureDate } from "./state.ts";
import { el } from "./dom.ts";

type Source = { id: string; title: string; url?: string };
const kinds = ["birth", "death"] as const;

export function editDates(person: Figure | undefined, sources: Source[]) {
  const container = el("figureDates");
  container.replaceChildren();
  const readers = kinds.map((key) => {
    const name = key === "birth" ? "Birth" : "Death";
    const section = document.createElement("section");
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = "Add " + name.toLowerCase() + " date";
    const places = document.createElement("div");
    places.className = "group";
    places.id = key + "Places";
    section.append(places, button);
    container.append(section);
    const rows = new Map<HTMLElement, FigureDate>();
    function add(date: FigureDate) {
      const details = document.createElement("details");
      const summary = document.createElement("summary");
      details.open = !date.year;
      const refresh = () => {
        const parts = [date.day, date.month, date.year].filter(Boolean).join("/");
        summary.textContent =
          name + " · " + (parts ? parts + " " + date.era : "New report") + " · " + date.status;
      };
      refresh();
      const row = document.createElement("fieldset");
      row.className = "group";
      details.append(summary, row);
      rows.set(details, date);
      const legend = document.createElement("legend");
      legend.textContent = name + " date";
      row.append(legend);
      function field(label: string, key: keyof FigureDate, options?: string[], maximum?: number) {
        const wrapper = document.createElement("label");
        wrapper.className = key === "original" ? "field wide" : "field";
        const caption = document.createElement("span");
        caption.className = "name";
        caption.textContent = label;
        const input = options ? document.createElement("select") : document.createElement("input");
        if (input instanceof HTMLSelectElement) {
          for (const option of options!) input.add(new Option(option, option));
        } else if (key !== "original") {
          input.type = "number";
          input.min = "1";
          if (maximum) input.max = String(maximum);
        }
        input.required = key !== "month" && key !== "day";
        input.value = String(date[key] ?? "");
        input.oninput = () => {
          if (!input.value) Reflect.deleteProperty(date, key);
          else Reflect.set(date, key, input.type === "number" ? Number(input.value) : input.value);
        };
        input.addEventListener("input", refresh);
        wrapper.append(caption, input);
        row.append(wrapper);
      }
      field("Hijri era", "era", ["AH", "BH"]);
      field("Year", "year");
      field("Month", "month", undefined, 12);
      field("Day", "day", undefined, 30);
      field("Precision", "precision", ["exact", "approximate"]);
      field("Review status", "status", ["accepted", "disputed", "unreviewed"]);
      field("Original wording", "original");
      const evidence = document.createElement("div");
      evidence.className = "field wide help";
      if (!date.citations?.length) evidence.textContent = "No citation recorded";
      for (const citation of date.citations ?? []) {
        const source = sources.find((s) => s.id === citation.source_id);
        const line = document.createElement("div");
        const link = document.createElement("a");
        if (source?.url && /^https?:\/\//.test(source.url)) {
          link.href = source.url;
          link.target = "_blank";
          link.rel = "noopener noreferrer";
        }
        link.textContent = source?.title ?? citation.source_id;
        line.append(link, " · " + citation.locator);
        if (citation.quote) line.append(" — “" + citation.quote + "”");
        evidence.append(line);
      }
      for (const note of Object.values(date.notes ?? {})) {
        const line = document.createElement("div");
        line.dir = "auto";
        line.textContent = note;
        evidence.append(line);
      }
      const remove = document.createElement("button");
      remove.type = "button";
      remove.textContent = "Remove date";
      remove.onclick = () => {
        rows.delete(details);
        details.remove();
      };
      row.append(evidence, remove);
      button.before(details);
    }
    for (const date of person?.[key]?.dates ?? []) add(structuredClone(date));
    button.onclick = () =>
      add({ era: "AH", precision: "exact", status: "unreviewed", original: "" });
    return (target: Figure) => {
      target[key] = { ...target[key], dates: [...rows.values()] };
    };
  });
  return (target: Figure) => readers.forEach((read) => read(target));
}
