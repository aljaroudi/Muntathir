import assert from "node:assert/strict"
import { prayer_times, initSync, baseline_month, baseline_start, qibla, verse_index, heading_error, reading_minutes } from "../target/web/muntathir_core.js"
import table from "../../ummalqura.json"

initSync({ module: await Bun.file(new URL("../target/web/muntathir_core_bg.wasm", import.meta.url)).arrayBuffer() })
assert.ok(Math.abs(qibla(40.7128, -74.0059)! - 58.48) < 0.01)
assert.equal(qibla(NaN, 0), undefined)
assert.equal(heading_error(1, 359), 2)
assert.equal(verse_index(12, 30), 359)
assert.equal(reading_minutes(201), 2)
let day = Date.parse(table.start) / 86400000
let month = table.first.year * 12 + table.first.month - 1
for (const length of table.lengths) {
  assert.equal(baseline_start(month), day)
  for (let i = 0; i < (length === "9" ? 29 : 30); i++) assert.equal(baseline_month(day++), month)
  month++
}
assert.equal(baseline_month(day), undefined)

const rows = await Bun.file(new URL("../../../telegram/test/prayer-vectors.csv", import.meta.url)).text()
const schedules = rows.trim().split("\n")
assert.ok(schedules.length > 1200)
for (const row of schedules) {
  const [, lat, lon, method, date, expected] = row.split(",")
  const actual = prayer_times(Date.parse(date) / 86400000, +lat, +lon, method[0].toLowerCase() + method.slice(1), 10)
  assert.equal(actual.join(" "), expected, row + " => " + actual.join(" "))
}
