import { prayer_times } from '../../../shared/generated/core/index.js'
import type { Day } from './day.ts'

export const METHODS = ['tehran', 'jafari', 'ummAlQura'] as const
export type Method = (typeof METHODS)[number]
export const DEFAULT_METHOD: Method = 'tehran'

export const TIMES = [
  'imsak',
  'fajr',
  'sunrise',
  'dhuhr',
  'asr',
  'sunset',
  'maghrib',
  'isha',
  'midnight',
] as const
export type TimeName = (typeof TIMES)[number]
export const PRAYERS: readonly TimeName[] = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']
export type Moment = { name: TimeName; at: number }
export type Place = { latitude: number; longitude: number }

export function validPlace({ latitude, longitude }: Place): boolean {
  return (
    Number.isFinite(latitude) &&
    Number.isFinite(longitude) &&
    Math.abs(latitude) <= 90 &&
    Math.abs(longitude) <= 180
  )
}

/** Rust returns seconds in TIMES order, omitting midnight when tomorrow is unavailable. */
export function prayerTimes(place: Place, value: Day, method: Method): Moment[] {
  if (!validPlace(place) || !Number.isSafeInteger(value) || Math.abs(value) > 1_000_000) return []
  const seconds = prayer_times(value, place.latitude, place.longitude, method, 10)
  return Array.from(seconds, (at, index) => ({ name: TIMES[index]!, at: at * 1000 }))
}

export function nextPrayer(place: Place, today: Day, method: Method, now: number): Moment | null {
  for (const value of [today, today + 1]) {
    const found = prayerTimes(place, value, method).find(
      moment => moment.at > now && PRAYERS.includes(moment.name),
    )
    if (found) return found
  }
  return null
}

/** Sunset for religious-day rollover: always from a Jafari calculation, as in the apps. */
export function religiousSunset(place: Place, value: Day): number | null {
  return prayerTimes(place, value, 'jafari').find(moment => moment.name === 'sunset')?.at ?? null
}
