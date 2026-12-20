import events from "../events.json";
import titles from "../figures/event-titles.json";

type Text = Record<string, string>;
type Label = { id: string; title: Text };
type DateClaim = {
  year: number;
  month?: number;
  day?: number;
  era: string;
  status: string;
};
export type CalendarPerson = {
  id: string;
  verified?: boolean;
  display_names: Text;
  birth: { dates: DateClaim[] };
  death: { dates: DateClaim[] };
};

const labels: Record<string, { birth?: Label; death?: Label }> = titles;
// Use localized labels for newly dated figures until a full translation is supplied.
const prefixes: Record<string, string[]> = {
  ar: ["ولادة", "وفاة", "استشهاد"],
  de: ["Geburt", "Tod", "Martyrium"],
  en: ["Birth of", "Death of", "Martyrdom of"],
  es: ["Nacimiento de", "Muerte de", "Martirio de"],
  fa: ["ولادت", "وفات", "شهادت"],
  fr: ["Naissance de", "Décès de", "Martyre de"],
  id: ["Kelahiran", "Wafatnya", "Kesyahidan"],
  it: ["Nascita di", "Morte di", "Martirio di"],
  ja: ["誕生", "死去", "殉教"],
  ms: ["Kelahiran", "Kematian", "Kesyahidan"],
  ru: ["Рождение", "Кончина", "Мученичество"],
  tr: ["Doğum", "Vefat", "Şehadet"],
  ur: ["ولادتِ", "وفاتِ", "شہادتِ"],
  "zh-Hans": ["诞辰", "逝世", "殉道"],
  "zh-Hant": ["誕辰", "逝世", "殉道"],
};
const martyrs = new Set([
  "abbas-ibn-ali",
  "ali-al-akbar",
  "qasim-ibn-al-hasan",
  "abdullah-al-radi",
  "jafar-ibn-ali",
]);

function titleFor(person: CalendarPerson, kind: "birth" | "death"): Text {
  const index = kind === "birth" ? 0 : martyrs.has(person.id) ? 2 : 1;
  const names = person.display_names;
  return Object.fromEntries(
    Object.entries(prefixes).map(([locale, words]) => {
      const name =
        names[locale] ??
        (["fa", "ur"].includes(locale) ? names.ar : names.en) ??
        names.ar ??
        names.en ??
        person.id;
      const word = words[index];
      if (locale.startsWith("zh")) return [locale, name + word];
      if (locale === "ja") return [locale, name + "の" + word];
      return [
        locale,
        word + (["de", "ru", "tr"].includes(locale) ? ": " : " ") + name,
      ];
    }),
  );
}

const legacyIDs: Record<string, string> = {
  "hadi-birth-12-15": "hadi-birth-12-15",
  "hadi-birth-7-2": "hadi-birth",
  "khadija-death-9-10": "khadija-death-9-10",
};

export function calendarEvents(people: CalendarPerson[]) {
  const result: {
    id: string;
    month: number;
    day: number;
    year?: number;
    title: Text;
    figure_ids?: string[];
  }[] = [];
  for (const person of people) {
    if (!person.verified) continue;
    for (const kind of ["birth", "death"] as const) {
      const label = labels[person.id]?.[kind];
      const base = label?.id ?? person.id + "-" + kind;
      const seen = new Set<string>();
      // Prefer the accepted year if two reports share an anniversary.
      const reports = [...person[kind].dates].sort(
        (a, b) =>
          Number(b.status === "accepted") - Number(a.status === "accepted"),
      );
      for (const { month, day, year, era } of reports) {
        if ((era !== "AH" && era !== "BH") || !month || !day) continue;
        const key = month + "-" + day;
        if (seen.has(key)) continue;
        // Published ICS UIDs must stay attached to the same report.
        const legacyId = legacyIDs[base + "-" + key];
        const id = legacyId ?? (seen.size ? base + "-" + key : base);
        seen.add(key);
        result.push({
          id,
          month,
          day,
          year: era === "BH" ? -year : year,
          title: label?.title ?? titleFor(person, kind),
          figure_ids: [person.id],
        });
      }
    }
  }
  result.push(...events);
  if (new Set(result.map((e) => e.id)).size !== result.length)
    throw Error("Duplicate calendar event ID");
  return result.sort((a, b) => a.month - b.month || a.day - b.day);
}

export const calendarPath = import.meta.dir + "/../generated/events.json";
export const renderCalendar = (people: CalendarPerson[]) =>
  JSON.stringify(calendarEvents(people), null, 2) + "\n";

if (import.meta.main) {
  const data = await Bun.file(
    import.meta.dir + "/../figures/figures.json",
  ).json();
  await Bun.write(calendarPath, renderCalendar(data.people));
}
