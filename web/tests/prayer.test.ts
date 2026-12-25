import { expect, test } from 'bun:test'
import { cities } from '@/lib/cities'
import {
  loadPreferences,
  localDate,
  nextPrayer,
  savePreferences,
  schedule,
  times,
} from '@/lib/prayer'

const karbala = cities.find(c => c.slug === 'karbala')!
const newYork = cities.find(c => c.slug === 'new-york')!

test('all bilingual cities have distinct routes, working time zones and Rust calculations', () => {
  expect(new Set(cities.map(c => c.slug)).size).toBe(cities.length)
  for (const city of cities) {
    expect(city.slug).toMatch(/^[a-z]+(-[a-z]+)*$/)
    expect(city.ar).toMatch(/\p{Script=Arabic}/u)
    expect(localDate(city.zone)).toMatch(/^\d{4}-\d{2}-\d{2}$/)
    expect(schedule(city, '2026-03-11').map(t => t.name)).toEqual([...times])
  }
})

test('Karbala matches the Jafari Tehran reference schedule with ten-minute imsak', () => {
  // telegram/test/prayer-vectors.csv
  const actual = schedule(karbala, '2026-01-20')
  expect(actual.map(t => t.at / 1000)).toEqual([
    1768876200, 1768876800, 1768881900, 1768900500, 1768910760, 1768919100, 1768920240, 1768923120,
    1768941180,
  ])
  expect(nextPrayer(karbala, actual[1]!.at)).toEqual(actual[3]!)
  expect(nextPrayer(karbala, actual[7]!.at)).toEqual(schedule(karbala, '2026-01-21')[1]!)
})

test('day selection respects city midnight and daylight saving time', () => {
  const now = Date.parse('2026-07-05T04:15:00Z')
  expect(localDate(newYork.zone, now)).toBe('2026-07-05')
  expect(localDate(newYork.zone, Date.parse('2026-01-05T04:15:00Z'))).toBe('2026-01-04')
  expect(nextPrayer(newYork, now)).toEqual(schedule(newYork, '2026-07-05')[1]!)
})

test('invalid and polar dates never return a fabricated schedule', () => {
  expect(schedule(karbala, '2026-02-30')).toEqual([])
  expect(schedule(karbala, '')).toEqual([])
  const pole = { latitude: 89, longitude: 0, zone: 'UTC' }
  expect(schedule(pole, '2026-06-21')).toEqual([])
  expect(nextPrayer(pole, Date.parse('2026-06-21'))).toBeNull()
})

test('only city persists, GPS expires with session or selecting another city', () => {
  function storage() {
    const data = new Map<string, string>()
    return {
      data,
      getItem: (key: string) => data.get(key) ?? null,
      setItem: (key: string, value: string) => data.set(key, value),
      removeItem: (key: string) => data.delete(key),
    }
  }
  const saved = storage()
  const tab = storage()
  const defaults = { city: 'makkah' } as const
  const city = { city: 'karbala' } as const
  const gps = {
    latitude: 54.123,
    longitude: 12.345,
    zone: Intl.DateTimeFormat().resolvedOptions().timeZone,
  }
  const original = Object.getOwnPropertyDescriptors(globalThis)
  try {
    Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: saved })
    Object.defineProperty(globalThis, 'sessionStorage', { configurable: true, value: tab })
    expect(loadPreferences()).toEqual(defaults)
    expect(cities.some(c => c.slug === defaults.city)).toBe(true)
    saved.setItem('muntathir.method', 'ummAlQura')
    expect(loadPreferences()).toEqual(defaults)
    saved.removeItem('muntathir.method')
    saved.setItem('muntathir.city', 'obsolete')
    tab.setItem('muntathir.gps', JSON.stringify({ ...gps, longitude: 181 }))
    expect(loadPreferences()).toEqual(defaults)
    savePreferences(city)
    savePreferences({ ...city, city: '', gps })
    expect(loadPreferences().gps).toEqual(gps)
    expect([...saved.data.values()].sort()).toEqual(['karbala'])
    tab.data.clear()
    expect(loadPreferences()).toEqual(city)
    savePreferences({ ...city, city: '', gps })
    savePreferences(defaults)
    expect(tab.data.size).toBe(0)
    expect(loadPreferences()).toEqual(defaults)
    Object.defineProperty(globalThis, 'localStorage', {
      configurable: true,
      get() {
        throw new Error('blocked')
      },
    })
    savePreferences(city)
    expect(loadPreferences()).toEqual(defaults)
  } finally {
    for (const key of ['sessionStorage', 'localStorage'] as const) {
      if (original[key]) Object.defineProperty(globalThis, key, original[key])
      else Reflect.deleteProperty(globalThis, key)
    }
  }
})
