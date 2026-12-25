import { prayerMethod } from '@/lib/prayer'
import { cities } from '@/lib/cities'
export function GET() {
  return Response.json({
    version: 1,
    attribution:
      'Approximate city centers include rounded data from GeoNames (https://www.geonames.org/, CC BY 4.0)',
    methods: [prayerMethod],
    defaultMethod: prayerMethod,
    imsakMinutes: 10,
    cities,
  })
}
