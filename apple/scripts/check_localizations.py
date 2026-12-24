"""Check Apple interface translations, placeholders, and localized content."""

import json
import re
from pathlib import Path

APPLE = Path(__file__).resolve().parents[1]
# English is the source language, so translatable entries need no "en" localization.
LOCALES = {"ar", "fr", "de", "id", "it", "ja", "ms", "fa", "ru", "es", "tr", "ur", "zh-Hans", "zh-Hant"}


def strings(value):
    if "stringUnit" in value:
        yield value["stringUnit"]["value"]
    for variation in value.get("variations", {}).values():
        for child in variation.values():
            yield from strings(child)


def arguments(text):
    return sorted(re.sub(r"\d+\$", "", item) for item in re.findall(r"%(?:\d+\$)?(?:lld|@)|%%", text))


def main():
    catalog = json.loads((APPLE / "Muntathir/Localizable.xcstrings").read_text())["strings"]
    lessons = json.loads((APPLE / "Muntathir/Features/PrayerGuide/PrayerLessons.json").read_text())
    lesson_labels = {step["label"] for steps in lessons.values() for step in steps}
    assert lesson_labels <= catalog.keys(), f"Missing prayer steps: {lesson_labels - catalog.keys()}"
    manual_keys = sorted(key for key, entry in catalog.items() if entry.get("extractionState") == "manual")
    if manual_keys:
        raise SystemExit("Manual localization entries:\n" + "\n".join(repr(key) for key in manual_keys))
    for key, entry in catalog.items():
        localized = entry.get("localizations", {})
        locales = localized.keys()
        if entry.get("shouldTranslate", True):
            assert LOCALES <= localized.keys(), f"Missing locales: {key}"
            locales = LOCALES
        for locale in locales:
            values = list(strings(localized[locale]))
            assert values, f"Missing text: {locale}: {key}"
            for value in values:
                assert value.strip(), f"Empty text: {locale}: {key}"
                assert arguments(key) == arguments(value), f"Placeholder mismatch: {locale}: {key}"
                assert "{apple}" not in value and "{events}" not in value, f"Unresolved link: {locale}: {key}"
    events = json.loads((APPLE.parent / "shared/generated/events.json").read_text())
    figures = json.loads((APPLE.parent / "shared/figures/figures.json").read_text())
    figure_ids = {person["id"] for person in figures["people"]}
    for event in events:
        assert {"id", "month", "day", "title"} <= set(event), f"Missing event fields: {event.get('id')}"
        assert set(event) <= {"id", "month", "day", "year", "title", "figure_ids"}, f"Unexpected event details: {event['id']}"
        links = event.get("figure_ids", [])
        assert isinstance(links, list) and all(isinstance(link, str) and link in figure_ids for link in links), (
            f"Invalid figure links: {event['id']}"
        )
        assert len(links) == len(set(links)), f"Duplicate figure links: {event['id']}"
        titles = event["title"]
        assert isinstance(titles, dict) and "en" in titles, f"Missing English event title: {event['id']}"
        for locale, title in titles.items():
            assert isinstance(title, str) and title.strip(), f"Empty event title: {event['id']}: {locale}"
        if "year" in event:
            assert isinstance(event["year"], int), f"Invalid year: {event['id']}"
    assert "%lld AH" in catalog, "Missing year format: %lld AH"
    for locale in LOCALES:
        permission = (APPLE / "Muntathir" / f"{locale}.lproj/InfoPlist.strings").read_text()
        assert '"NSLocationWhenInUseUsageDescription"' in permission, f"Missing location purpose: {locale}"
        assert '"NSCameraUsageDescription"' in permission, f"Missing camera purpose: {locale}"
    print(f"Validated {len(catalog)} interface strings and {len(events)} observances in {len(LOCALES)} locales.")


if __name__ == "__main__":
    main()
