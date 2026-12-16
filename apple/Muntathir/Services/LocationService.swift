import CoreLocation
import Foundation
import Observation

@MainActor @Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    var onFix: ((SavedLocation, Bool) -> Void)?
    private var automatic = false
    private(set) var accessDenied = false
    var heading: Double?
    var headingAccuracy: Double?
    var message: String?
    private(set) var isLocating = false

    private let manager = CLLocationManager()
    private(set) var headingOwners: Set<UUID> = []
    private var awaitingAuthorization = false

    var hasAccurateHeading: Bool {
        guard let heading, heading.isFinite, (0 ..< 360).contains(heading),
              let headingAccuracy, headingAccuracy.isFinite
        else { return false }
        return (0 ... 10).contains(headingAccuracy)
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func locate(automatically: Bool = false) {
        guard !isLocating, !awaitingAuthorization else { return }
        let status = manager.authorizationStatus
        if automatically, status == .notDetermined || status == .denied || status == .restricted {
            return
        }
        automatic = automatically
        message = nil
        accessDenied = false
        switch status {
        case .notDetermined:
            awaitingAuthorization = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isLocating = true
            if automatically, let cached = manager.location, Self.usable(cached) {
                locationManager(manager, didUpdateLocations: [cached])
            } else {
                manager.requestLocation()
            }
        default:
            accessDenied = true
            message = String(localized: "Location access is disabled. Allow it in Settings.")
        }
    }

    static func usable(_ location: CLLocation, now: Date = .now) -> Bool {
        (0 ... 5000).contains(location.horizontalAccuracy)
            && (0 ... 60).contains(now.timeIntervalSince(location.timestamp))
            && CLLocationCoordinate2DIsValid(location.coordinate)
    }

    func startHeading(owner: UUID) {
        guard headingOwners.insert(owner).inserted, headingOwners.count == 1 else { return }
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
               ProcessInfo.processInfo.arguments.contains("--marketing-heading")
            {
                heading = 0
                headingAccuracy = 0
                return
            }
        #endif
        guard CLLocationManager.headingAvailable() else {
            message = String(
                localized:
                "Compass unavailable. Use the bearing from true north."
            )
            return
        }
        manager.startUpdatingHeading()
    }

    func stopHeading(owner: UUID) {
        headingOwners.remove(owner)
        guard headingOwners.isEmpty else { return }
        #if os(iOS)
            manager.stopUpdatingHeading()
        #endif
        heading = nil
        headingAccuracy = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // Permission changes from Qibla must not start a prayer-location request.
        if awaitingAuthorization, manager.authorizationStatus != .notDetermined {
            awaitingAuthorization = false
            locate()
        }
    }

    func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard let location = locations.last, Self.usable(location)
        else {
            locationManager(manager, didFailWithError: CLError(.locationUnknown))
            return
        }
        // Coordinates are sufficient. Device time zone supplies local civil time.
        let fix = SavedLocation(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            countryCode: "",
            timeZoneID: TimeZone.current.identifier
        )
        isLocating = false
        message = nil
        onFix?(fix, automatic)
    }

    func locationManager(
        _: CLLocationManager,
        didFailWithError error: Error
    ) {
        isLocating = false
        if automatic {
            return
        }
        accessDenied = (error as? CLError)?.code == .denied
        message = accessDenied ? String(localized: "Location access is disabled. Allow it in Settings.")
            : String(localized: "Could not find your location. Try again.")
    }

    func locationManager(
        _: CLLocationManager,
        didUpdateHeading newHeading: CLHeading
    ) {
        guard !headingOwners.isEmpty else { return }
        headingAccuracy = newHeading.headingAccuracy
        heading =
            newHeading.trueHeading >= 0 && newHeading.headingAccuracy >= 0
                ? newHeading.trueHeading : nil
    }
}
