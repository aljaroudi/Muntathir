// iPhone and iPad only: Macs have no compass or front-camera sujood tracking.
#if os(iOS)
    import SwiftUI

    struct RakaatQiblaHint: View {
        let qibla: QiblaLocationSession
        /// Kept between compass samples, so the hint doesn't flicker at the edge of alignment, as on the Qibla screen.
        @State private var aligned = false

        private var alignment: QiblaAlignment? {
            guard let location = qibla.location, let heading = qibla.heading else { return nil }
            let saved = SavedLocation(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                                      name: "", countryCode: "", timeZoneID: TimeZone.current.identifier)
            return QiblaAlignment(bearing: PrayerCalculator.qibla(saved), heading: heading.trueHeading)
        }

        var body: some View {
            Group {
                if let alignment {
                    if aligned {
                        Label("Aligned with Kaaba", systemImage: "checkmark.circle")
                    } else if alignment.error < 0 {
                        Label("Tilt left", systemImage: "arrow.counterclockwise")
                            .environment(\.layoutDirection, .leftToRight)
                    } else {
                        Label("Tilt right", systemImage: "arrow.clockwise")
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
            .onChange(of: alignment, initial: true) {
                aligned = alignment?.isAligned(previously: aligned) ?? false
            }
        }
    }
#endif
