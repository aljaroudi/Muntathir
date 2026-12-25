import { prayer_times, qibla as bearing } from '@shared/generated/core/index.js'
import { cities } from './cities'

export const methods = ['tehran', 'jafari', 'ummAlQura'] as const
export type Method = (typeof methods)[number]
export type Place = { latitude: number; longitude: number; zone: string }

// Rust returns UTC seconds in this order. Midnight can be absent.
export const times = [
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
export type TimeName = (typeof times)[number]
export type Moment = { name: TimeName; at: number }
const prayers: TimeName[] = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']
const dayMs = 86_400_000

export function localDate(zone: string, now = Date.now()): string {
  return new Intl.DateTimeFormat('sv-SE', { timeZone: zone }).format(now)
}

export function schedule(place: Place, date: string, method: Method): Moment[] {
  const instant = Date.parse(date)
  if (!Number.isFinite(instant) || new Date(instant).toISOString().slice(0, 10) !== date) return []
  const seconds = prayer_times(instant / dayMs, place.latitude, place.longitude, method, 10)
  return Array.from(seconds, (value, index) => ({ name: times[index]!, at: value * 1000 }))
}

export function nextPrayer(place: Place, method: Method, now = Date.now()): Moment | null {
  const today = localDate(place.zone, now)
  const tomorrow = new Date(Date.parse(today) + dayMs).toISOString().slice(0, 10)
  for (const date of [today, tomorrow]) {
    const next = schedule(place, date, method).find(t => t.at > now && prayers.includes(t.name))
    if (next) return next
  }
  return null
}

export function qibla(place: Place) {
  return bearing(place.latitude, place.longitude)
}

export type Preferences = { city: string; method: Method; gps?: Place }

const cityKey = 'muntathir.city'
const methodKey = 'muntathir.method'
const gpsKey = 'muntathir.gps'

export function loadPreferences(): Preferences {
  const prefs: Preferences = { city: '', method: 'tehran' }
  try {
    const city = localStorage.getItem(cityKey)
    const method = localStorage.getItem(methodKey)
    prefs.city = cities.find(c => c.slug === city)?.slug ?? ''
    prefs.method = methods.find(m => m === method) ?? 'tehran'
  } catch {
    // Private browsing may disable persistent storage.
  }
  try {
    const gps = JSON.parse(sessionStorage.getItem(gpsKey) ?? 'null')
    if (
      gps &&
      Number.isFinite(gps.latitude) &&
      Number.isFinite(gps.longitude) &&
      qibla(gps) !== undefined
    ) {
      prefs.gps = {
        latitude: gps.latitude,
        longitude: gps.longitude,
        zone: Intl.DateTimeFormat().resolvedOptions().timeZone,
      }
    }
  } catch {
    // Unavailable or malformed session data leaves the saved city active.
  }
  return prefs
}

export function savePreferences({ city, method, gps }: Preferences) {
  try {
    if (gps)
      sessionStorage.setItem(
        gpsKey,
        JSON.stringify({ latitude: gps.latitude, longitude: gps.longitude })
      )
    else sessionStorage.removeItem(gpsKey)
  } catch {
    // Never fall back to persistent storage for coordinates.
  }
  try {
    if (!gps) localStorage.setItem(cityKey, city)
    localStorage.setItem(methodKey, method)
  } catch {
    // The current page works even when storage is blocked.
  }
}
