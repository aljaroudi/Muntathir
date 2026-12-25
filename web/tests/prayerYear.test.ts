import { expect, test } from 'bun:test'
import { dayMs, iso, start } from '@/lib/dates'
import { schedule } from '@/lib/prayer'
import { prayerYear } from '@/lib/prayerYear'

const city = { latitude: 40.7, longitude: -74, zone: 'America/New_York' }
test('leap year prayer curves use local wall time across the spring clock change', () => {
  const y = prayerYear(city, Date.UTC(2024, 1, 29) / dayMs, false)
  expect(y.days).toHaveLength(366)
  expect(y.quarters.map(iso)).toEqual(['2024-01-01', '2024-04-01', '2024-07-01', '2024-10-01'])
  const i = Date.UTC(2024, 2, 10) / dayMs - y.first
  expect(y.days[i]!.dhuhr!.hour - y.days[i - 1]!.dhuhr!.hour).toBeCloseTo(1, 1)
})
test('Hijri year boundaries use corrected starts and keep the same civil day and readings', () => {
  const selected = start(1448 * 12) - 1
  const lunar = prayerYear(city, selected, true)
  expect(lunar.first).toBe(start(1447 * 12))
  expect(lunar.days.length).toBe(selected + 1 - lunar.first)
  const gregorian = prayerYear(city, selected, false)
  expect(lunar.days.at(-1)).toEqual(gregorian.days[selected - gregorian.first])
  for (const { name, at } of schedule(city, iso(selected))) {
    if (name === 'fajr' || name === 'dhuhr' || name === 'maghrib')
      expect(lunar.days.at(-1)![name]!.at).toEqual(at)
  }
})
test('missing polar schedules leave gaps', () => {
  const y = prayerYear(
    { latitude: 89, longitude: 0, zone: 'UTC' },
    Date.UTC(2026, 5, 21) / dayMs,
    false
  )
  expect(y.days[171]).toEqual({})
})
