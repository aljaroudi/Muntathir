use std::f64::consts::PI;
fn radians(x: f64) -> f64 {
    x.to_radians()
}
fn degrees(x: f64) -> f64 {
    x.to_degrees()
}
fn normalized(x: f64) -> f64 {
    x.rem_euclid(360.)
}
fn sin(x: f64) -> f64 {
    x.sin()
}
fn cos(x: f64) -> f64 {
    x.cos()
}
fn tan(x: f64) -> f64 {
    x.tan()
}
fn asin(x: f64) -> f64 {
    x.asin()
}
fn atan2(y: f64, x: f64) -> f64 {
    y.atan2(x)
}
fn hypot(x: f64, y: f64) -> f64 {
    x.hypot(y)
}
fn sqrt(x: f64) -> f64 {
    x.sqrt()
}
fn angle(x: f64) -> f64 {
    (x % 360.).to_radians()
}
fn eccentric_anomaly(mean: f64, eccentricity: f64) -> f64 {
    let mut result = mean;
    for _ in 0..5 {
        result -=
            (result - eccentricity * result.sin() - mean) / (1. - eccentricity * result.cos());
    }
    result
}

#[derive(uniffi::Record)]
pub struct SolarResult {
    pub elevation: f64,
    pub apparent: f64,
    pub azimuth: f64,
    pub rising: bool,
    pub progress: Option<f64>,
    pub base: f64,
    pub amplitude: f64,
    pub half_day: Option<f64>,
}
#[derive(uniffi::Record)]
pub struct LunarResult {
    pub elevation: f64,
    pub azimuth: f64,
    pub fraction: f64,
    pub waxing: bool,
    pub progress: Option<f64>,
    pub parallactic: f64,
}

// NOAA/Meeus solar coordinates. All public angles are degrees except the arc half-angle.
#[uniffi::export]
pub fn solar_position(seconds: f64, latitude: f64, longitude: f64) -> Option<SolarResult> {
    if !seconds.is_finite()
        || !(-90.0..=90.0).contains(&latitude)
        || !(-180.0..=180.0).contains(&longitude)
    {
        return None;
    }
    let t = (seconds / 86400.0 + 2_440_587.5 - 2_451_545.0) / 36525.0;
    let mean_longitude = normalized(280.46646 + t * (36000.76983 + t * 0.0003032));
    let anomaly = radians(357.52911 + t * (35999.05029 - 0.0001537 * t));
    let eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
    let center = sin(anomaly) * (1.914602 - t * (0.004817 + 0.000014 * t))
        + sin(2.0 * anomaly) * (0.019993 - 0.000101 * t)
        + sin(3.0 * anomaly) * 0.000289;
    let omega = radians(125.04 - 1934.136 * t);
    let apparent_longitude = radians(mean_longitude + center - 0.00569 - 0.00478 * sin(omega));
    let obliquity = radians(
        23.0 + (26.0 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0
            + 0.00256 * cos(omega),
    );
    let declination = asin(sin(obliquity) * sin(apparent_longitude));
    let y = tan(obliquity / 2.0).powi(2);
    let l = radians(mean_longitude);
    let equation_of_time = 4.0
        * degrees(
            y * sin(2.0 * l) - 2.0 * eccentricity * sin(anomaly)
                + 4.0 * eccentricity * y * sin(anomaly) * cos(2.0 * l)
                - 0.5 * y * y * sin(4.0 * l)
                - 1.25 * eccentricity * eccentricity * sin(2.0 * anomaly),
        );
    let utc_minutes = (seconds % 86400.) / 60.0;
    let hour_angle =
        radians(normalized((utc_minutes + equation_of_time + 4.0 * longitude) / 4.0) - 180.0);
    let phi = radians(latitude);
    let altitude = (sin(phi) * sin(declination) + cos(phi) * cos(declination) * cos(hour_angle))
        .clamp(-1., 1.)
        .asin();
    let elevation = degrees(altitude);
    let azimuth = normalized(
        degrees(atan2(
            sin(hour_angle),
            cos(hour_angle) * sin(phi) - tan(declination) * cos(phi),
        )) + 180.0,
    );
    let tangent = tan(altitude);
    let refraction = if elevation > 85. {
        0.
    } else if elevation > 5. {
        (58.1 / tangent - 0.07 / tangent.powi(3) + 0.000086 / tangent.powi(5)) / 3600.
    } else if elevation > -0.575 {
        (1735.
            + elevation * (-518.2 + elevation * (103.4 + elevation * (-12.79 + elevation * 0.711))))
            / 3600.
    } else {
        -20.772 / tangent / 3600.
    };
    let horizon = radians(-0.833).sin();
    let base = phi.sin() * declination.sin();
    let amplitude = phi.cos() * declination.cos();
    let half_day = if base - amplitude >= horizon {
        Some(PI)
    } else if base + amplitude <= horizon || elevation < -0.833 {
        None
    } else {
        Some(((horizon - base) / amplitude).clamp(-1., 1.).acos())
    };
    Some(SolarResult {
        elevation,
        apparent: elevation + refraction,
        azimuth,
        rising: hour_angle < 0.,
        progress: half_day.map(|h| progress(hour_angle, h)),
        base,
        amplitude,
        half_day,
    })
}

fn progress(hour: f64, half: f64) -> f64 {
    if half > 0. {
        ((hour + half) / (2. * half)).clamp(0., 1.)
    } else {
        0.5
    }
}

// Approximate topocentric Moon. Orbital elements from https://www.stjarnhimlen.se/comp/ppcomp.html
#[uniffi::export]
pub fn lunar_position(seconds: f64, latitude: f64, longitude: f64) -> Option<LunarResult> {
    if !seconds.is_finite()
        || !(-90.0..=90.0).contains(&latitude)
        || !(-180.0..=180.0).contains(&longitude)
    {
        return None;
    }

    let radians = PI / 180.;
    let days = seconds / 86400. + 2440587.5 - 2451543.5;
    let solar_perigee = angle(282.9404 + 4.70935e-5 * days);
    let solar_mean = angle(356.0470 + 0.9856002585 * days);
    let solar_eccentricity = 0.016709 - 1.151e-9 * days;
    let solar_e = eccentric_anomaly(solar_mean, solar_eccentricity);
    let solar_x = cos(solar_e) - solar_eccentricity;
    let solar_y = sqrt(1.0 - solar_eccentricity * solar_eccentricity) * sin(solar_e);
    let solar_longitude = atan2(solar_y, solar_x) + solar_perigee;

    let node = angle(125.1228 - 0.0529538083 * days);
    let inclination = angle(5.1454);
    let perigee = angle(318.0634 + 0.1643573223 * days);
    let mean = angle(115.3654 + 13.0649929509 * days);
    let eccentricity = 0.0549;
    let eccentric = eccentric_anomaly(mean, eccentricity);
    let orbital_x = 60.2666 * (cos(eccentric) - eccentricity);
    let orbital_y = 60.2666 * sqrt(1.0 - eccentricity * eccentricity) * sin(eccentric);
    let orbital_angle = atan2(orbital_y, orbital_x) + perigee;
    let mut distance = hypot(orbital_x, orbital_y);
    let x = cos(node) * cos(orbital_angle) - sin(node) * sin(orbital_angle) * cos(inclination);
    let y = sin(node) * cos(orbital_angle) + cos(node) * sin(orbital_angle) * cos(inclination);
    let z = sin(orbital_angle) * sin(inclination);
    let mut lunar_longitude = atan2(y, x);
    let mut lunar_latitude = atan2(z, hypot(x, y));
    let elongation = mean + perigee + node - solar_mean - solar_perigee;
    let latitude_argument = mean + perigee;
    // Principal solar perturbations of the lunar orbit, in degrees and Earth radii.
    let longitude_terms = [
        (-1.274, mean - 2.0 * elongation),
        (0.658, 2.0 * elongation),
        (-0.186, solar_mean),
        (-0.059, 2.0 * mean - 2.0 * elongation),
        (-0.057, mean - 2.0 * elongation + solar_mean),
        (0.053, mean + 2.0 * elongation),
        (0.046, 2.0 * elongation - solar_mean),
        (0.041, mean - solar_mean),
        (-0.035, elongation),
        (-0.031, mean + solar_mean),
        (-0.015, 2.0 * latitude_argument - 2.0 * elongation),
        (0.011, mean - 4.0 * elongation),
    ];
    lunar_longitude += longitude_terms
        .iter()
        .map(|(weight, term)| weight * term.sin())
        .sum::<f64>()
        * radians;
    let latitude_terms = [
        (-0.173, latitude_argument - 2.0 * elongation),
        (-0.055, mean - latitude_argument - 2.0 * elongation),
        (-0.046, mean + latitude_argument - 2.0 * elongation),
        (0.033, latitude_argument + 2.0 * elongation),
        (0.017, 2.0 * mean + latitude_argument),
    ];
    lunar_latitude += latitude_terms
        .iter()
        .map(|(weight, term)| weight * term.sin())
        .sum::<f64>()
        * radians;
    distance -= 0.58 * cos(mean - 2.0 * elongation) + 0.46 * cos(2.0 * elongation);

    let obliquity = angle(23.4393 - 3.563e-7 * days);
    let ecliptic_x = distance * cos(lunar_longitude) * cos(lunar_latitude);
    let ecliptic_y = distance * sin(lunar_longitude) * cos(lunar_latitude);
    let ecliptic_z = distance * sin(lunar_latitude);
    let sidereal = angle(280.46061837 + 360.98564736629 * (days - 1.5) + longitude);
    let phi = latitude * radians;
    let geocentric_latitude = phi - angle(0.1924) * sin(2.0 * phi);
    let observer_radius = 0.99833 + 0.00167 * cos(2.0 * phi);
    // Subtract the observer's position before converting to the local horizon (lunar parallax).
    let equatorial_x = ecliptic_x - observer_radius * cos(geocentric_latitude) * cos(sidereal);
    let equatorial_y = ecliptic_y * cos(obliquity)
        - ecliptic_z * sin(obliquity)
        - observer_radius * cos(geocentric_latitude) * sin(sidereal);
    let equatorial_z = ecliptic_y * sin(obliquity) + ecliptic_z * cos(obliquity)
        - observer_radius * sin(geocentric_latitude);
    let declination = atan2(equatorial_z, hypot(equatorial_x, equatorial_y));
    let hour_angle = atan2(
        sin(sidereal - atan2(equatorial_y, equatorial_x)),
        cos(sidereal - atan2(equatorial_y, equatorial_x)),
    );
    let base = sin(phi) * sin(declination);
    let amplitude = cos(phi) * cos(declination);
    let elevation = (base + amplitude * cos(hour_angle)).clamp(-1., 1.).asin() / radians;
    let azimuth = atan2(
        sin(hour_angle),
        cos(hour_angle) * sin(phi) - tan(declination) * cos(phi),
    ) / radians
        + 180.0;
    let visible = if elevation < 0. {
        None
    } else if base - amplitude >= 0. {
        Some(progress(hour_angle, PI))
    } else {
        Some(progress(
            hour_angle,
            (-base / amplitude).clamp(-1., 1.).acos(),
        ))
    };
    let separation = (cos(lunar_latitude) * cos(lunar_longitude - solar_longitude))
        .clamp(-1., 1.)
        .acos();
    let solar_distance = hypot(solar_x, solar_y) * 23454.8;
    let phase = atan2(
        solar_distance * sin(separation),
        distance - solar_distance * cos(separation),
    );
    Some(LunarResult {
        elevation,
        azimuth,
        fraction: (1. + phase.cos()) / 2.,
        waxing: sin(lunar_longitude - solar_longitude) >= 0.,
        progress: visible,
        parallactic: atan2(
            sin(hour_angle),
            tan(phi) * cos(declination) - sin(declination) * cos(hour_angle),
        ) / radians,
    })
}
