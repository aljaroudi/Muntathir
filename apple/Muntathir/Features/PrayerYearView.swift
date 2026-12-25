import Charts
import SwiftUI

struct PrayerYearPreview: View {
    let location: SavedLocation
    let method: PrayerMethod
    let engine: CalendarEngine
    let today: Date
    let grayscale: Double
    let skyBackground: Bool
    @State private var hasAppeared = false
    @State private var year: PrayerYear?
    @State private var expanded = false

    var body: some View {
        let key = PrayerYear.Key(location: location, method: method, engine: engine, date: today, hijri: false)
        Button { expanded = true } label: {
            Card(skyBackground: skyBackground, spacing: 12) {
                HStack {
                    Label("Prayer times", systemImage: "chart.xyaxis.line").font(.headline).foregroundStyle(.primary)
                    Spacer()
                    Text(key.year, format: .number.grouping(.never)).foregroundStyle(.secondary)
                    Image(systemName: "chevron.forward").font(.caption.bold())
                }
                Group {
                    if let year, year.key == key {
                        PrayerPlot(year: year, compact: true)
                            .overlay { DayMarker(index: engine.distance(year.dates[0], today), count: year.dates.count) }
                    } else {
                        Color.secondary.opacity(0.08)
                    }
                }
                .frame(height: 88)
                .clipShape(.rect(cornerRadius: 12))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(year?.key != key)
        .accessibilityIdentifier("prayerYear")
        .sheet(isPresented: $expanded) {
            if let year {
                PrayerYearDetail(initial: year, engine: engine, selection: today)
                    .grayscale(grayscale)
            }
        }
        .onScrollVisibilityChange(threshold: 0.01) { visible in
            if visible { hasAppeared = true }
        }
        .task(id: hasAppeared ? key : nil) {
            guard hasAppeared, year?.key != key else { return }
            year = try? await PrayerYear.load(key, engine: engine)
        }
    }
}

private struct DayMarker: View {
    let index: Int
    let count: Int

    var body: some View {
        GeometryReader { geometry in
            Rectangle().fill(.white).frame(width: 2)
                .shadow(color: .black, radius: 2)
                .position(x: geometry.size.width * CGFloat(index) / CGFloat(count - 1), y: geometry.size.height / 2)
        }
    }
}

private extension PrayerName {
    var curveColor: Color {
        switch self {
        case .fajr: .cyan
        case .dhuhr: .yellow
        default: .white
        }
    }
}

private struct PrayerPlot: View {
    let year: PrayerYear
    let compact: Bool

    var body: some View {
        // Charts groups all plots by series, including the contrasting underlay.
        Chart {
            ForEach(PrayerName.allCases.filter(\.isRequired)) { prayer in
                let points = year.curves[prayer] ?? []
                ForEach([true, false], id: \.self) { outline in
                    LinePlot(points,
                             x: .value(Text(verbatim: "Day"), \.day),
                             y: .value(Text(verbatim: "Hour"), \.plotHeight),
                             series: .value(Text(verbatim: "Segment"), outline ? \.outlineSeries : \.series))
                        .foregroundStyle(outline ? Color.black.opacity(0.7) : prayer.curveColor)
                        .lineStyle(StrokeStyle(lineWidth: (compact ? 1.4 : 2.5) + (outline ? 1.6 : 0)))
                }
            }
        }
        .chartXScale(domain: 0 ... (year.dates.count - 1), range: .plotDimension(padding: 0))
        .chartYScale(domain: 0 ... 24, range: .plotDimension(padding: 0))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .background {
            if let sky = year.sky { Image(decorative: sky, scale: 1).resizable() }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

private struct PrayerYearDetail: View {
    let initial: PrayerYear
    let engine: CalendarEngine
    @State var selection: Date
    @State private var hijri = false
    @State private var cache = [PrayerYear.Key: PrayerYear]()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let key = PrayerYear.Key(location: initial.key.location, method: initial.key.method, engine: engine, date: selection, hijri: hijri)
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Calendar", selection: $hijri) {
                        Text("Gregorian").tag(false)
                        Text("Hijri").tag(true)
                    }.pickerStyle(.segmented)
                    if let year = key == initial.key ? initial : cache[key] {
                        let index = engine.distance(year.dates[0], selection)
                        if year.dates.indices.contains(index) {
                            detail(year, index: index)
                        }
                    } else {
                        ProgressView().frame(height: 320)
                    }
                }.padding()
            }
            .navigationTitle("Prayer times")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task(id: key) {
            if key != initial.key, cache[key] == nil {
                cache[key] = try? await PrayerYear.load(key, engine: engine)
            }
        }
    }

    @ViewBuilder private func detail(_ year: PrayerYear, index: Int) -> some View {
        let style = Date.FormatStyle(locale: locale, calendar: engine.gregorian, timeZone: engine.timeZone)
        let gregorian = selection.formatted(style.weekday(.abbreviated).day().month(.wide).year())
        let resolved = engine.resolve(selection)
        let names = HijriMonth.names(locale: locale)
        let number = IntegerFormatStyle<Int>.number.locale(locale).grouping(.never)
        let lunar = "\(resolved.day.formatted(number)) \(names[resolved.month.month - 1]) \(resolved.month.year.formatted(number))"
        VStack(spacing: 4) {
            Text(verbatim: hijri ? lunar : gregorian).font(.headline)
            Text(verbatim: hijri ? gregorian : lunar).font(.subheadline).foregroundStyle(.secondary)
        }
        let readings = PrayerName.allCases.filter(\.isRequired).map { prayer in
            (prayer, year.times[index][prayer]?.formatted(style.hour().minute()) ?? "—")
        }
        // Fixed wall-clock ticks must stay six hours apart on daylight-saving days.
        let clock = Date.FormatStyle(locale: locale, timeZone: .gmt).hour().minute()
        let hours = (0 ... 4).map { Date(timeIntervalSince1970: Double($0 * 21600)).formatted(clock) }
        let spoken = readings.map { "\($0.0.title) \($0.1)" }.joined(separator: ", ")
        HStack(spacing: 6) {
            VStack {
                ForEach(0 ... 4, id: \.self) { tick in
                    if tick > 0 { Spacer() }
                    Text(verbatim: hours[tick])
                }
            }.font(.caption2.monospacedDigit())
            PrayerPlot(year: year, compact: false)
                .overlay {
                    Canvas { context, size in
                        var grid = Path()
                        for month in [3, 6, 9] {
                            let x = size.width * CGFloat(year.months[month]) / CGFloat(year.dates.count - 1)
                            grid.move(to: CGPoint(x: x, y: 0))
                            grid.addLine(to: CGPoint(x: x, y: size.height))
                        }
                        context.stroke(grid, with: .color(.white.opacity(0.24)), lineWidth: 0.75)
                    }
                    DayMarker(index: index, count: year.dates.count)
                }
                .clipShape(.rect(cornerRadius: 14))
                .contentShape(Rectangle())
                .overlay {
                    GeometryReader { proxy in
                        Color.clear.contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                                let fraction = min(1, max(0, value.location.x / max(1, proxy.size.width)))
                                selection = year.dates[Int((fraction * CGFloat(year.dates.count - 1)).rounded())]
                            })
                    }
                }
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: 320)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("prayerYearSelection")
        .accessibilityLabel("Prayer times")
        .accessibilityValue(Text(verbatim: "\(gregorian), \(lunar), \(spoken)"))
        .accessibilityAdjustableAction { direction in
            let next = index + (direction == .increment ? 1 : -1)
            if year.dates.indices.contains(next) { selection = year.dates[next] }
        }
        HStack(spacing: 6) {
            ZStack {
                ForEach(hours.indices, id: \.self) { Text(verbatim: hours[$0]) }
            }.font(.caption2.monospacedDigit()).hidden()
            HStack(spacing: 0) {
                ForEach([0, 3, 6, 9], id: \.self) { month in
                    let date = year.dates[year.months[month]]
                    Text(verbatim: hijri ? names[month] : date.formatted(style.month(.abbreviated)))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.font(.caption).environment(\.layoutDirection, .leftToRight)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
        layout {
            ForEach(readings, id: \.0) { prayer, time in
                VStack(spacing: 6) {
                    Image(systemName: prayer.symbol).foregroundStyle(prayer.curveColor)
                        .padding(7).background(Color(red: 0.1, green: 0.16, blue: 0.3).gradient, in: Circle()).accessibilityHidden(true)
                    Text(verbatim: prayer.title).font(.subheadline)
                    Text(verbatim: time)
                        .font(.headline.monospacedDigit())
                }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
            }
        }
    }
}
