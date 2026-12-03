"""Generate the Swift prayer guide's offline Arabic recitations with Gemini."""
import base64
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen

root = Path(__file__).resolve().parents[2]
resources = root / "apple/Muntathir/Resources"
# Lessons and recitations ship in the `prayer-guide` asset pack.
guide = root / "apple/AssetPacks/PrayerGuide"
key = os.getenv("GEMINI_API_KEY")
if not key:
    key = next(line.partition("=")[2].strip().strip("\"'") for line in
               (root / "backend/.env").read_text().splitlines() if line.startswith("GEMINI_API_KEY="))
model = "gemini-3.8-flash-tts"
labels = {"Qunūt": "qunut", "Opening takbīr": "takbir", "Takbīr": "takbir", "Bow": "ruku",
          "First prostration": "sujud", "Second prostration": "sujud", "Stand upright": "standing",
          "Sit upright": "sitting", "Recite the four tasbīḥāt": "tasbihat",
          "Final tashahhud": "final-testimony", "Tashahhud": "testimony", "Salām": "salam",
          "Prepare to rise": "rise", "Recite al-Fātiḥah": "fatihah",
          "Example sūrah · Al-Ikhlāṣ (112)": "ikhlas"}
with sqlite3.connect(resources / "Quran/quran.db") as db:
    fatihah = "\n".join(row[0] for row in db.execute("select text from quran where sura=1 order by aya"))
clips = {}
for steps in json.loads((guide / "PrayerLessons.json").read_text()).values():
    for step in steps:
        label = step["label"]
        if label in labels:
            words = fatihah if label == "Recite al-Fātiḥah" else "".join(p["text"] for p in step["phrases"])
            assert clips.setdefault(labels[label], words) == words
        else:
            assert not step["phrases"]

for name, words in clips.items():
    dest = guide / f"prayer-{name}.m4a"
    if dest.exists():
        continue
    payload = {"contents": [{"parts": [{"text": words}]}],
               "generationConfig": {"responseModalities": ["AUDIO"], "speechConfig": {"languageCode": "ar", "voiceConfig": {"prebuiltVoiceConfig": {"voiceName": "Charon"}}}}}
    req = Request(f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
                  data=json.dumps(payload).encode(), headers={"x-goog-api-key": key, "Content-Type": "application/json"})
    for attempt in range(4):
        try:
            with urlopen(req, timeout=150) as response:
                candidate = json.load(response)["candidates"][0]
            break
        except HTTPError as error:
            if error.code not in {429, 500, 503} or attempt == 3:
                raise SystemExit(f"{name}: Gemini HTTP {error.code}: " + json.loads(error.read())["error"]["message"].replace(key, "[redacted]"))
            time.sleep(10 * (attempt + 1))
    assert candidate.get("finishReason") == "STOP", name
    audio = next(p["inlineData"] for p in candidate["content"]["parts"] if "inlineData" in p)
    wav = audio["mimeType"] == "audio/wav"
    assert wav or "rate=24000" in audio["mimeType"], audio["mimeType"]
    pcm = base64.b64decode(audio["data"], validate=True)
    assert len(pcm) > 12000 and any(pcm), name
    temp = dest.with_suffix(".tmp.m4a")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", *([] if wav else ["-f", "s16le", "-ar", "24000", "-ac", "1"]),
                    "-i", "-", "-c:a", "aac", "-b:a", "64k", str(temp)], input=pcm, check=True)
    temp.replace(dest)
    print(name, dest.stat().st_size, "bytes", flush=True)

(guide / "PrayerAudio.json").write_text(json.dumps(labels, ensure_ascii=False, indent=2) + "\n")
