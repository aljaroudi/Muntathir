"""Compile the three sections of Nahj and verify links from the original export."""
import hashlib
import json
from pathlib import Path

DATA = Path(__file__).resolve().parents[1] / "nahj"


def revised_rows(old):
    by_work = {}
    for row in old:
        key = row["category"].lower(), row["chapterInCategoryId"]
        by_work.setdefault(key, []).append(row)
    # Pin the v8 identities. A reordered export with the same titles and count could misdirect saved passages.
    identities = sorted((r["id"], r["category"], r["chapterInCategoryId"]) for r in old)
    digest = hashlib.sha256(json.dumps(identities).encode()).hexdigest()
    if digest != "aa3e9fdd10fd8a15e4bdb471a9114be33c2d88d56e3bb0d6bc6eb057861daaed":
        raise ValueError("Expected the complete original Nahj export (32.json)")
    result = []
    for section, count in (("sermons", 241), ("letters", 79), ("sayings", 480)):
        works = json.loads((DATA / f"{section}.json").read_bytes())
        if [w["number"] for w in works] != list(range(1, count + 1)):
            raise ValueError(f"Missing or reordered Nahj {section}")
        for work in works:
            number = work["number"]
            originals = by_work.pop((section, number))
            if any(r["chapter"] != work["title_en"] for r in originals):
                raise ValueError(f"Changed Nahj source: {section} {number}")
            arabic = work.get("arabic_clean") or work["arabic"]
            english = work.get("english_full") or work["english"]
            for note in work.get("commentary") or []:
                if note.get("arabic"):
                    arabic += "\n\n" + note["arabic"]
                if note.get("english"):
                    english += "\n\n" + note["english"]
            result.append(dict(id=len(result) + 1, categoryId=section, chapterInCategoryId=number,
                               chapter=work["title_en"], heading=work["title_ar"],
                               file=f"nahj-{section}-{number}.json", arabicText=arabic,
                               englishText=english, legacy=[r["id"] for r in originals]))
    if by_work:
        raise ValueError("Unmapped original Nahj entries")
    return result
