export type City = {
  slug: string
  en: string
  ar: string
  latitude: number
  longitude: number
  zone: string
}

function city(en: string, ar: string, latitude: number, longitude: number, zone: string): City {
  return { slug: en.toLowerCase().replaceAll(' ', '-'), en, ar, latitude, longitude, zone }
}

// Approximate city centers, not individual mosques. Najaf, Samarra and Qatif
// coordinates rounded from GeoNames (https://www.geonames.org/, CC BY 4.0).
export const cities = [
  city('Karbala', 'كربلاء', 32.616, 44.0249, 'Asia/Baghdad'),
  city('Najaf', 'النجف', 32.0259, 44.3463, 'Asia/Baghdad'),
  city('Baghdad', 'بغداد', 33.3152, 44.3661, 'Asia/Baghdad'),
  city('Basra', 'البصرة', 30.5085, 47.7804, 'Asia/Baghdad'),
  city('Samarra', 'سامراء', 34.1959, 43.8857, 'Asia/Baghdad'),
  city('Qom', 'قم', 34.6401, 50.8764, 'Asia/Tehran'),
  city('Tehran', 'طهران', 35.6892, 51.389, 'Asia/Tehran'),
  city('Mashhad', 'مشهد', 36.2605, 59.6168, 'Asia/Tehran'),
  city('Makkah', 'مكة المكرمة', 21.3891, 39.8579, 'Asia/Riyadh'),
  city('Medina', 'المدينة المنورة', 24.5247, 39.5692, 'Asia/Riyadh'),
  city('Riyadh', 'الرياض', 24.7136, 46.6753, 'Asia/Riyadh'),
  city('Jeddah', 'جدة', 21.5433, 39.1728, 'Asia/Riyadh'),
  city('Dammam', 'الدمام', 26.4207, 50.0888, 'Asia/Riyadh'),
  city('Qatif', 'القطيف', 26.5654, 50.0089, 'Asia/Riyadh'),
  city('Manama', 'المنامة', 26.2235, 50.5876, 'Asia/Bahrain'),
  city('Kuwait City', 'مدينة الكويت', 29.3759, 47.9774, 'Asia/Kuwait'),
  city('Doha', 'الدوحة', 25.2854, 51.531, 'Asia/Qatar'),
  city('Dubai', 'دبي', 25.2048, 55.2708, 'Asia/Dubai'),
  city('Abu Dhabi', 'أبو ظبي', 24.4539, 54.3773, 'Asia/Dubai'),
  city('Muscat', 'مسقط', 23.588, 58.3829, 'Asia/Muscat'),
  city('Beirut', 'بيروت', 33.8938, 35.5018, 'Asia/Beirut'),
  city('Damascus', 'دمشق', 33.5138, 36.2765, 'Asia/Damascus'),
  city('Jerusalem', 'القدس', 31.7683, 35.2137, 'Asia/Jerusalem'),
  city('Amman', 'عمّان', 31.9539, 35.9106, 'Asia/Amman'),
  city('Cairo', 'القاهرة', 30.0444, 31.2357, 'Africa/Cairo'),
  city('Istanbul', 'إسطنبول', 41.0082, 28.9784, 'Europe/Istanbul'),
  city('Karachi', 'كراتشي', 24.8607, 67.0011, 'Asia/Karachi'),
  city('Lahore', 'لاهور', 31.5204, 74.3587, 'Asia/Karachi'),
  city('Mumbai', 'مومباي', 19.076, 72.8777, 'Asia/Kolkata'),
  city('Delhi', 'دلهي', 28.6139, 77.209, 'Asia/Kolkata'),
  city('Dhaka', 'دكا', 23.8103, 90.4125, 'Asia/Dhaka'),
  city('Jakarta', 'جاكرتا', -6.2088, 106.8456, 'Asia/Jakarta'),
  city('Kuala Lumpur', 'كوالالمبور', 3.139, 101.6869, 'Asia/Kuala_Lumpur'),
  city('Singapore', 'سنغافورة', 1.3521, 103.8198, 'Asia/Singapore'),
  city('London', 'لندن', 51.5074, -0.1278, 'Europe/London'),
  city('Paris', 'باريس', 48.8566, 2.3522, 'Europe/Paris'),
  city('Berlin', 'برلين', 52.52, 13.405, 'Europe/Berlin'),
  city('Toronto', 'تورونتو', 43.6532, -79.3832, 'America/Toronto'),
  city('New York', 'نيويورك', 40.7128, -74.006, 'America/New_York'),
  city('Chicago', 'شيكاغو', 41.8781, -87.6298, 'America/Chicago'),
  city('Dearborn', 'ديربورن', 42.3223, -83.1763, 'America/Detroit'),
  city('Los Angeles', 'لوس أنجلوس', 34.0522, -118.2437, 'America/Los_Angeles'),
  city('Sydney', 'سيدني', -33.8688, 151.2093, 'Australia/Sydney'),
]
