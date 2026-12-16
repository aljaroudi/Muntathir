// iPhone and iPad only: Macs have no compass or front-camera sujood tracking.
#if os(iOS)
    import MapKit
    import SwiftUI

    struct QiblaView: View {
        @Environment(\.scenePhase) private var scenePhase
        @Environment(\.isPresented) private var isPresented
        @Environment(\.openURL) private var openURL
        @State private var session = QiblaLocationSession()
        @State private var visible = false
        @State private var aligned = false
        /// The haptic band, kept between compass samples so it changes only past an edge.
        @State private var band: QiblaAlignment.Feedback = .none
        /// Moves the fix and its heading ring beside an active fold, to the centre of the larger side.
        @State private var foldOffset: CGFloat = 0

        private var alignment: QiblaAlignment? {
            guard let location = session.location, let heading = session.heading else { return nil }
            let saved = SavedLocation(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                                      name: "", countryCode: "", timeZoneID: TimeZone.current.identifier)
            return QiblaAlignment(bearing: PrayerCalculator.qibla(saved), heading: heading.trueHeading)
        }

        private var feedback: QiblaAlignment.Feedback {
            guard visible, scenePhase == .active else { return .none }
            return band
        }

        var body: some View {
            Group {
                if let location = session.location {
                    QiblaMap(location: location, aligned: aligned, focusOffset: foldOffset, onOrientationChange: session.orientHeading)
                        .accessibilityLabel(Text("Current location and direction to the Kaaba"))
                        .accessibilityIdentifier("qibla-map-ready")
                        .overlay {
                            if let heading = session.heading {
                                ZStack {
                                    Circle()
                                        .stroke(aligned ? Color.green : .white.opacity(0.6), lineWidth: aligned ? 4 : 2)
                                        .frame(width: 76, height: 76)
                                    Image(systemName: "location.north.fill")
                                        .font(.system(size: 18))
                                        .foregroundStyle(aligned ? .green : .white)
                                        .offset(y: -28)
                                        .rotationEffect(.degrees(heading.trueHeading))
                                        .accessibilityLabel(Text("Device direction"))
                                        .accessibilityIdentifier("qibla-heading-indicator")
                                }
                                .shadow(color: .black.opacity(0.6), radius: 3)
                                .offset(x: foldOffset)
                                .allowsHitTesting(false)
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)
                        .ignoresSafeArea()
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            let width = proxy.size.width
                            let side = TodayPageGeometry.read(proxy).clearSide(in: width, content: width / 2 - 38 ... width / 2 + 38)
                            return side.map { ($0.lowerBound + $0.upperBound - width) / 2 } ?? 0
                        } action: { foldOffset = $0 }
                        .overlay(alignment: .bottom) {
                            alignmentBadge
                                .padding(.horizontal, 24)
                                .padding(.bottom, 24)
                        }
                } else {
                    ContentUnavailableView {
                        Label("Precise location required", systemImage: "location")
                    } description: {
                        switch session.status {
                        case .settings:
                            Text("Allow location access and Precise Location in Settings to find Qibla.")
                        case .failed:
                            Text("Could not get a precise current location. Try again outdoors.")
                        default:
                            Text("Finding your precise current location…")
                        }
                    } actions: {
                        if session.status == .locating {
                            ProgressView()
                        } else {
                            if session.status == .settings {
                                Button("Open Settings") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) {
                                        openURL(url)
                                    }
                                }
                            }
                            Button("Retry") { session.retry() }
                        }
                    }
                    .accessibilityIdentifier("qibla-location-required")
                }
            }
            .navigationTitle("Qibla")
            .navigationBarTitleDisplayMode(.inline)
            // Full screen when pushed from Tools. As a tab of its own it's the tab's first screen, and without the
            // tab bar there would be no way to another tab.
            .toolbar(isPresented ? .hidden : .automatic, for: .tabBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .onChange(of: alignment, initial: true) {
                aligned = alignment?.isAligned(previously: aligned) ?? false
                band = alignment?.feedback(aligned: aligned, previously: band) ?? .none
            }
            .task(id: feedback) {
                if feedback == .aligned {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else if let pulse = feedback.pulse {
                    // Pulse on entering a band, then at its pace, so the pace changes the moment the band does.
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    while !Task.isCancelled, visible, scenePhase == .active {
                        generator.impactOccurred(intensity: pulse.intensity)
                        generator.prepare()
                        do { try await Task.sleep(for: .seconds(pulse.interval)) } catch { return }
                    }
                }
            }
            .onAppear { visible = true; updateSession() }
            .onDisappear { visible = false; session.stop() }
            .onChange(of: scenePhase) { updateSession() }
            .task {
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    session.refresh()
                }
            }
        }

        private var alignmentBadge: some View {
            HStack(spacing: 10) {
                if aligned {
                    Label {
                        Text("Aligned with Kaaba")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    .accessibilityIdentifier("qibla-aligned")
                } else if let alignment {
                    Image(systemName: alignment.error < 0 ? "arrow.counterclockwise" : "arrow.clockwise")
                        .environment(\.layoutDirection, .leftToRight)
                    Text(alignment.error < 0 ? LocalizedStringKey("Turn left") : LocalizedStringKey("Turn right"))
                    Text(Measurement(value: abs(alignment.error), unit: UnitAngle.degrees),
                         format: .measurement(width: .narrow, usage: .asProvided,
                                              numberFormatStyle: .number.precision(.fractionLength(0))))
                        .monospacedDigit()
                } else {
                    Label("Compass unavailable", systemImage: "location.slash")
                }
            }
            .font(.headline)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.regularMaterial, in: .capsule)
            .accessibilityElement(children: .combine)
        }

        private func updateSession() {
            // Inactive passes, as while Control Center or a permission prompt is up, so only leaving the screen or
            // the app stops the compass. Starting again would also clear the fix and map.
            if visible, scenePhase != .background {
                if session.startedAt == nil {
                    session.start()
                }
            } else {
                session.stop()
            }
        }
    }

    struct QiblaMap: UIViewRepresentable {
        // Same destination as Adhan's Qibla calculation.
        static let kaaba = CLLocationCoordinate2D(latitude: 21.4225241, longitude: 39.8261818)
        let location: CLLocation
        var aligned = false
        /// How far right of centre the fix sits.
        var focusOffset: CGFloat = 0
        var onOrientationChange: (UIInterfaceOrientation) -> Void = { _ in }

        func makeCoordinator() -> Coordinator {
            Coordinator()
        }

        func makeUIView(context: Context) -> QiblaMapView {
            let map = QiblaMapView()
            map.delegate = context.coordinator
            map.onOrientationChange = onOrientationChange
            map.insetsLayoutMarginsFromSafeArea = false
            map.layoutMargins = .zero
            map.mapType = .hybrid
            map.isScrollEnabled = false
            map.isZoomEnabled = false
            map.isRotateEnabled = false
            map.isPitchEnabled = false
            map.showsCompass = false
            map.pointOfInterestFilter = .excludingAll
            return map
        }

        func updateUIView(_ map: QiblaMapView, context: Context) {
            map.focusOffset = focusOffset
            // The screen redraws with every compass sample; recolour only when alignment changes.
            if context.coordinator.colored != aligned {
                context.coordinator.colored = aligned
                context.coordinator.aligned = aligned
                map.tintColor = aligned ? .systemGreen : .systemTeal
                for overlay in map.overlays {
                    if let renderer = map.renderer(for: overlay) as? MKPolylineRenderer {
                        renderer.strokeColor = aligned ? .systemGreen : .systemTeal
                    }
                }
            }
            // Supply only the validated fix; MapKit must not start a second location stream.
            if context.coordinator.location != location {
                map.removeAnnotations(map.annotations)
                map.addAnnotation(QiblaUserLocation(location: location))
                context.coordinator.location = location
            }
            if context.coordinator.coordinate?.latitude != location.coordinate.latitude
                || context.coordinator.coordinate?.longitude != location.coordinate.longitude
            {
                context.coordinator.coordinate = location.coordinate
                map.removeOverlays(map.overlays)
                var points = [location.coordinate, Self.kaaba]
                map.addOverlay(MKGeodesicPolyline(coordinates: &points, count: points.count))
                map.centerOnFix(location.coordinate)
            }
        }

        final class Coordinator: NSObject, MKMapViewDelegate {
            var coordinate: CLLocationCoordinate2D?
            var location: CLLocation?
            var aligned = false
            /// The alignment the map's colours show, if they've been set.
            var colored: Bool?

            func mapView(_: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
                let view = MKUserLocationView(annotation: annotation, reuseIdentifier: nil)
                view.isEnabled = false
                return view
            }

            func mapView(_: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
                let renderer = MKPolylineRenderer(overlay: overlay)
                renderer.strokeColor = aligned ? .systemGreen : .systemTeal
                renderer.lineWidth = 4
                return renderer
            }
        }
    }

    private final class QiblaUserLocation: MKUserLocation {
        private let fix: CLLocation
        override var location: CLLocation? {
            fix
        }

        override var coordinate: CLLocationCoordinate2D {
            fix.coordinate
        }

        init(location: CLLocation) {
            fix = location
            super.init()
        }
    }

    final class QiblaMapView: MKMapView {
        var onOrientationChange: (UIInterfaceOrientation) -> Void = { _ in }
        private var lastOrientation: UIInterfaceOrientation?
        private var focus: CLLocationCoordinate2D?
        private var lastSize: CGSize = .zero
        var focusOffset: CGFloat = 0 {
            didSet {
                if focusOffset != oldValue {
                    updateRegion()
                }
            }
        }

        func centerOnFix(_ coordinate: CLLocationCoordinate2D) {
            focus = coordinate
            updateRegion()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if let orientation = window?.windowScene?.effectiveGeometry.interfaceOrientation, orientation != lastOrientation {
                lastOrientation = orientation
                onOrientationChange(orientation)
            }
            guard bounds.size != lastSize else { return }
            lastSize = bounds.size
            updateRegion()
        }

        private func updateRegion() {
            guard let focus, bounds.width > 0, bounds.height > 0 else { return }
            setRegion(MKCoordinateRegion(center: focus, latitudinalMeters: 150 * bounds.height / bounds.width,
                                         longitudinalMeters: 150), animated: false)
            if focusOffset != 0 {
                // Shift the map so the fix lands under the offset heading ring.
                setCenter(convert(CGPoint(x: bounds.midX - focusOffset, y: bounds.midY), toCoordinateFrom: self), animated: false)
            }
        }
    }
#endif
