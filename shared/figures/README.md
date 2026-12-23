# Religious figures

- `figures.json`: the editable dataset. Its `$schema` points to the adjacent schema, so editors with JSON Schema support validate it.
- `schema.json`: JSON Schema (Draft 2020-12).

The app bundles the dataset, so changes ship with app updates. The web build publishes the verified subset at `/figures/figures.json` and `/figures/schema.json`. That feed keeps legacy string notes and citation arrays so older app versions keep working.

## Compatibility

Version 2 groups dates and places under birth and death. Both apps also read version 1, including nested date components. The web feed stays at version 1 with its own frozen schema in `web/src/lib/figures-v1.schema.json`.

Keep additive fields optional. For incompatible changes, bump the version and ship readers for both formats before distributing new packs. Test the old fixture, current dataset, and legacy feed together.

## People

- Give each person a permanent, unique ID (for example `prophet-muhammad`). Names are never identifiers.
- Set `verified: true` after review. Unverified people, and any relationships that involve them, are hidden from the app and the web feed.
- For mother subtitles, list the featured child IDs in the group’s `mother_of`. Apps match each child to her or his mother by parentage, independent of row position.
- Add every figure's ID to exactly one `browser_groups[].figure_ids`. The group order sets the section order. Within a section, the apps follow the listed IDs unless `sort_by_name` is true, in which case they sort by localized display name.
- Add relatives even when little is known about them. Use empty arrays for unknown values, and never invent them.
- `display_names`, `notes`, `birth.place`, and `death.place` map language tags to text.
- The lineage follows accepted biological fathers. Each step uses the child’s `gender` and localized personal `name`. Set `lineage_name` only for a customary form like أبي طالب. Keep the recorded `full_name` independent of the generated lineage.
- `names` maps language tag (for example `ar` or `ar-Latn`) to name kind: `name`, `full_name` (one string each), and `surname`, `kunya`, `laqab`, `nisba`, `nickname`, `title` (string arrays).

## Family links

- `parentages`: each entry is one claim about a child's parents. `father_id` or `mother_id` may be `null`, but not both. `kind` is biological, adoptive, or foster. Ancestry must not contain cycles.
- `unions`: each marriage gets its own ID, including a remarriage to the same person. A parentage may reference a union, and if it does, its parents must match that union's partners. Parenthood alone doesn't imply marriage.
- Store competing accounts as separate parentage entries, and never merge them. More than one accepted biological pair for the same child needs review.
- Never store sibling or child lists; they're derived from biological parentages. Siblings are full when both known parents match, half when exactly one does, and of uncertain degree when a parent is unknown. Never assume uncertain siblings are half-siblings.

## Dates

`birth.dates` and `death.dates` are arrays of independent claims, so keep competing reports side by side. Each claim records its `original` wording, era, precision, evidence, and optional notes.

- All dates are Hijri. Use `AH` or `BH`. The version 1 web feed restores the explicit `calendar` field.
- Each claim has a positive `year` and optional `month` and `day`. There is no year zero. The legacy web feed wraps these fields in `start`.
- Use `exact` when the given parts are asserted or `approximate` for an estimate.
- Never convert Hijri dates silently. If you add a conversion, explain it in the notes.
- The schema only checks component bounds, so review day validity and ordering by hand.

The app estimates age from the first accepted birth/death pair in the same calendar. It doesn't convert lunar years to solar years.

For `muhammad-al-mahdi` alone, the app measures age against the current Hijri day.

## Calendar

Edit births and deaths here and other observances in `shared/events.json`.
Run `bun shared/scripts/events.ts` from the repository root after manual changes.
Commit the resulting `shared/generated/events.json` so native bundles, widgets, web, ICS and Telegram use identical data. The literature editor regenerates it on save.

All complete Hijri reports for verified people appear in the calendar, including alternatives. Reports sharing a day and month produce one anniversary per person and kind, preferring the accepted year. The calendar uses negative years for BH. `event-titles.json` preserves translated titles and published identifiers without storing dates. New entries use localized labels with the figure’s display name.

In the literature editor choose **Review figure dates…** to find disputed, unreviewed or uncited claims. Check the source links before changing status. A source documenting a commemoration may differ from the historical date.

## Evidence

Parentages, unions, and dates carry a `status` and a `citations` array:

- `status` is `accepted`, `disputed`, or `unreviewed`. It's an editorial judgment, not a claim of consensus.
- Each citation has a source ID, a precise `locator`, and an optional short quote.
- Keep unsourced entries `unreviewed`.
- Record differing traditions in the notes and keep each one's citations.

## Calendar migration review

The calendar includes all complete Hijri claims, including 20 Rajab for Sukayna. The [Warith al-Anbiya study](https://warithanbia.com/dissertations/printed/11) discusses possible years but does not establish that day. The exact date remains unreviewed. The [1447 AH calendar](https://www.sistani.org/downloads/ahelleh1447hj.pdf) supports the additional reports for Abu Talib, Khadija, Hamza and al-Hadi, and identifies the Fourth Deputy on page 21. Each claim links to its evidence in the editor.

The following older calendar entries have no matching complete claim. Keep them out of annual events until the listed gaps are resolved.

| Reports | Open question |
| --- | --- |
| Ibrahim and Isa births | The calendar had no year. The figure schema requires one. |
| Ruqayya birth | [Al-Mojib](https://almojib.com/ar/question/408985) gives competing years and flags disagreement on the day. |
| Umm Kulthum death | The figure has an approximate year. The [Imam Ali Shrine account](https://en.imamali.net/16462/introducing-lady-umm-kulthum-the-daughter-of-amir-al-muminin/) describes a later death without establishing the calendar day. |
| Al-Qasim ibn al-Kadhim death | The cited birth report does not establish his death date. |
| Alternate births of al-Hasan and alternate deaths of al-Askari, al-Baqir, al-Hadi, al-Kadhim and al-Sadiq | The extra dates need independent citations. The primary dates remain. |
| Additional deaths of Abu Talib and Khadija | Keep the reported years together on the supported anniversaries. The extra days still need evidence. |
