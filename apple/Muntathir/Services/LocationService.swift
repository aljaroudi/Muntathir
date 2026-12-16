import CoreLocation
import MapKit
import Observation

@MainActor @Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    var results: [MKMapItem] = []
    var current: SavedLocation?
    var heading: Double?
    var headingAccuracy: Double?
    var message: String?
    private(set) var searchMessage: String?
    private var isSearching = false
    private(set) var isLocating = false
    var isBusy: Bool {
        isSearching || isLocating
    }

    private let manager = CLLocationManager()
    private(set) var headingOwners: Set<UUID> = []
    private var requestID = UUID()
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

    func search(_ query: String) async {
        guard !Task.isCancelled else { return }
        let id = UUID()
        requestID = id
        results = []
        searchMessage = nil
        isSearching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard isSearching else { return }
        defer {
            if requestID == id {
                isSearching = false
            }
        }
        do {
            try await Task.sleep(for: .milliseconds(350))
            guard requestID == id else { return }
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.resultTypes = .address
            let response = try await MKLocalSearch(request: request).start()
            guard requestID == id, !Task.isCancelled else { return }
            results = response.mapItems
            if results.isEmpty {
                searchMessage = String(localized: "No places found.")
            }
        } catch {
            if requestID == id, !Task.isCancelled {
                searchMessage = String(
                    localized:
                    "Place search is unavailable. Try again when online."
                )
            }
        }
    }

    func saved(_ item: MKMapItem) -> SavedLocation? {
        guard let zone = item.timeZone else {
            searchMessage = String(
                localized: "This place has no time zone. Choose a nearby city."
            )
            return nil
        }
        let name = [item.addressRepresentations?.cityWithContext, item.name]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        return SavedLocation(
            latitude: item.location.coordinate.latitude,
            longitude: item.location.coordinate.longitude,
            name: name ?? String(localized: "Selected location"),
            countryCode: item.addressRepresentations?.region?.identifier ?? "",
            timeZoneID: zone.identifier
        )
    }

    func locate() {
        message = nil
        current = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            awaitingAuthorization = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isLocating = true
            manager.requestLocation()
        default:
            message = String(
                localized:
                "Location access is disabled. Search for a city instead."
            )
        }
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
        guard let location = locations.last, location.horizontalAccuracy >= 0,
              CLLocationCoordinate2DIsValid(location.coordinate)
        else {
            locationManager(manager, didFailWithError: CLError(.locationUnknown))
            return
        }
        // Coordinates are sufficient. Device time zone supplies local civil time.
        current = SavedLocation(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            name: String(localized: "Device location"),
            countryCode: "",
            timeZoneID: TimeZone.current.identifier
        )
        isLocating = false
        message = nil
    }

    func locationManager(
        _: CLLocationManager,
        didFailWithError _: Error
    ) {
        isLocating = false
        message = String(
            localized:
            "Could not find your location. Search for a city instead."
        )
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
