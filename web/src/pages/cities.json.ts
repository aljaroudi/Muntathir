import { methods } from '@/lib/prayer'
import { cities } from '@/lib/cities'
export function GET() {
  return Response.json({
    version: 1,
    attribution:
      'Approximate city centers include rounded data from GeoNames (https://www.geonames.org/, CC BY 4.0)',
    methods,
    defaultMethod: 'tehran',
    imsakMinutes: 10,
    cities,
  })
}
