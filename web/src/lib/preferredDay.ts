import { cities } from './cities'
import { loadPreferences, localDate } from './prayer'
import { dayMs } from './dates'
export function preferredDay(zone?: string) {
  if (!zone) {
    const { city, gps } = loadPreferences()
    zone =
      gps?.zone ??
      cities.find(c => c.slug === city)?.zone ??
      Intl.DateTimeFormat().resolvedOptions().timeZone
  }
  return Date.parse(localDate(zone)) / dayMs
}
