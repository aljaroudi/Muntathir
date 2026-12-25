"""Refresh the small, source-linked web selection from the native content build."""
import json
import sqlite3
from pathlib import Path

web = Path(__file__).resolve().parents[1]
db = sqlite3.connect(f"file:{web.parent}/build/rulings/dist/rulings.db?mode=ro", uri=True)
db.row_factory = sqlite3.Row
topics = {
    "ablution": ("02761", "01350"),
    "friday": ("0555", "01185"),
    "congregation": ("02756", "01154"),
    "moon": ("0483", "01266"),
    "fasting": ("02820", "02662"),
    "eid": ("0556", "01180"),
}
output = {}
for slug, ids in topics.items():
    output[slug] = {}
    for lang, site_id in zip(("ar", "en"), ids):
        rows = db.execute("""
            SELECT t.title, q.question, q.answer, q.url FROM topic t
            JOIN placement p ON t.id=p.topic_id JOIN question q ON q.id=p.question_id
            WHERE t.authority_code='sistani' AND t.language_code=? AND t.site_id=?
              AND q.kind='qa' ORDER BY p.position
        """, (lang, site_id)).fetchall()
        if not rows:
            raise ValueError((lang, site_id))
        output[slug][lang] = dict(title=rows[0]['title'], entries=[
            dict(question=r['question'], answer=r['answer'], url=r['url']) for r in rows
        ])
(web / 'src/lib/rulings.json').write_text(json.dumps(output, ensure_ascii=False, indent=2)+'\n')
