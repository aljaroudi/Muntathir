"""Refresh the full library from the native content build."""
import gzip
import json
import sqlite3
from collections import defaultdict
from pathlib import Path

web = Path(__file__).resolve().parents[1]
db = sqlite3.connect(f"file:{web.parent}/build/rulings/dist/rulings.db?mode=ro", uri=True)
db.row_factory = sqlite3.Row
# Keep the full offline snapshot out of public/. Astro renders each volume once,
# independent of the interface language. Preserve all topic placements and notes.

notes = defaultdict(list)
for row in db.execute("SELECT * FROM footnote ORDER BY rowid"):
    notes[row["topic_id"], row["entry_id"]].append(row["label"] + " " + row["body"])

catalog = []
seen = set()
for source in db.execute("""
    SELECT DISTINCT a.code, a.name_ar, a.name_en, l.code AS lang, l.name, l.direction
    FROM authority a JOIN entry e ON e.authority_code=a.code
    JOIN language l ON l.code=e.language_code ORDER BY a.sort_order, l.code
"""):
    key = source["code"] + "-" + source["lang"]
    pages = []
    size = 0
    for r in db.execute("""
        SELECT t.id AS topic, t.title, q.id, q.question, q.answer, q.url, q.context
        FROM topic t JOIN placement p ON p.topic_id=t.id
        JOIN question q ON q.id=p.question_id
        WHERE t.authority_code=? AND t.language_code=?
        ORDER BY t.position,t.id,p.position
    """, (source["code"],source["lang"])):
        seen.add(r["id"])
        entry = [r["id"],r["question"],r["answer"],r["url"],notes[r["topic"],r["id"]]]
        length = len(json.dumps(entry, ensure_ascii=False).encode())
        if not pages or size + length > 90000:
            pages.append([])
            size = 0
        page = pages[-1]
        if not page or page[-1]["id"] != r["topic"]:
            page.append(dict(id=r["topic"],title=r["context"] or r["title"],
                             notes=notes[r["topic"],None], entries=[]))
        page[-1]["entries"].append(entry)
        size += length
    catalog.append(dict(source, key=key, pages=pages))
assert len(seen) == db.execute("SELECT count(*) FROM entry").fetchone()[0]
(web / "content/rulings.json.gz").write_bytes(gzip.compress(
    json.dumps(catalog,ensure_ascii=False,separators=(',',':')).encode(),compresslevel=6,mtime=0))
