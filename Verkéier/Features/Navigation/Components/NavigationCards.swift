import SwiftUI

/// The white card all parts of the bottom sheet share.
struct NavigationCardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: .rect(cornerRadius: 22, style: .continuous)
            )
    }
}

/// A ride with its stop, time and how much time there is to reach it.
struct NavigationRideCard: View {
    let ride: NavigationSheetContent.Ride
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        badge
                        time
                    }
                    note
                    Text(ride.title).font(.headline)
                }
            } else {
                HStack(spacing: 12) {
                    badge
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ride.title).font(.headline)
                        if let subtitle = ride.subtitle {
                            Text(subtitle).font(.subheadline).foregroundStyle(Color.navigationSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 1) {
                        time
                        note
                    }
                }
            }
        }
        .modifier(NavigationCardBackground())
        .accessibilityElement(children: .combine)
    }

    private var badge: some View {
        NavigationGlyphView(glyph: .line(ride.line, ride.mode.navigationVehicle), size: 34)
    }

    @ViewBuilder private var time: some View {
        if let time = ride.time {
            Text(time)
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .strikethrough(ride.isTimeStruck)
        }
    }

    @ViewBuilder private var note: some View {
        if let note = ride.note {
            Text(note)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ride.level.color)
        }
    }
}

extension NavigationSheetContent.Level {
    /// Dark enough for text on a light card, light enough on a dark one.
    var color: Color {
        switch self {
        case .neutral: .navigationSecondary
        case .good: Color(light: .init(red: 0.1, green: 0.478, blue: 0.212), dark: NavigationStyle.onTime)
        case .tight: Color(light: .init(red: 0.659, green: 0.263, blue: 0), dark: NavigationStyle.late)
        case .lost: Color(light: .init(red: 0.769, green: 0.149, blue: 0.114), dark: NavigationStyle.cancelled)
        }
    }
}

extension Color {
    /// The system's secondary grey has too little contrast to read while walking.
    static let navigationSecondary = Color(
        light: .init(red: 0.388, green: 0.388, blue: 0.412),
        dark: .init(red: 0.659, green: 0.659, blue: 0.682)
    )

    init(light: Color, dark: Color) {
        let light = UIColor(light)
        let dark = UIColor(dark)
        self.init(uiColor: UIColor { @Sendable in $0.userInterfaceStyle == .dark ? dark : light })
    }
}

/// Free bikes or docks.
struct NavigationBikeCard: View {
    let bike: NavigationSheetContent.Bike
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 14) {
            if typeSize.isAccessibilitySize {
                // The title repeats the number and needs the width.
            } else if let count = bike.count {
                Text(count, format: .number)
                    .font(.title.weight(.heavy))
                    .foregroundStyle(
                        count == 0
                            ? NavigationSheetContent.Level.tight.color : Color(light: NavigationStyle.bike, dark: .teal)
                    )
                    .accessibilityHidden(true)
            } else {
                NavigationGlyphView(glyph: .bike, size: 34)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(bike.title).font(.headline)
                if let subtitle = bike.subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(Color.navigationSecondary)
                }
            }
        }
        .modifier(NavigationCardBackground())
        .accessibilityElement(children: .combine)
    }
}

struct NavigationDestinationCard: View {
    let name: String

    var body: some View {
        Label(name, systemImage: "flag.fill")
            .font(.headline)
            .modifier(NavigationCardBackground())
    }
}

/// Where the vehicle still stops, from the last stop it left.
struct NavigationStopList: View {
    let stops: [NavigationSheetContent.Stop]
    let mode: TransportMode
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(stops) { stop in
                row(stop)
            }
        }
        .modifier(NavigationCardBackground())
    }

    private var color: Color { NavigationStyle.color(mode.navigationVehicle) }

    private func row(_ stop: NavigationSheetContent.Stop) -> some View {
        let isYours = stop.state == .yours
        let isPassed = stop.state == .passed
        // Large text leaves no room for the time beside the name.
        let columns =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 14))
        return HStack(spacing: 14) {
            line(stop)
            columns {
                VStack(alignment: .leading, spacing: 3) {
                    Text(stop.name)
                        .font(isYours ? .headline.weight(.bold) : .body)
                    if stop.numberChange.count == 2 {
                        HStack(spacing: 6) {
                            badge(stop.numberChange[0])
                            Image(systemName: "arrow.right").font(.caption.bold())
                            badge(stop.numberChange[1])
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let time = stop.time {
                    Text(time)
                        .font(isYours ? .headline.weight(.bold) : .body)
                        .monospacedDigit()
                }
            }
        }
        .foregroundStyle(isPassed ? Color.navigationSecondary : .primary)
        .padding(.vertical, isYours ? 10 : 8)
        .background(alignment: .leading) { track(stop).frame(width: 20) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isYours ? .isSelected : [])
    }

    private func badge(_ line: String) -> some View {
        NavigationGlyphView(glyph: .line(line, mode.navigationVehicle), size: 20)
    }

    private func line(_ stop: NavigationSheetContent.Stop) -> some View {
        let isYours = stop.state == .yours
        return Circle()
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
            .strokeBorder(stop.state == .passed ? Color.gray : color, lineWidth: 3)
            .overlay { if isYours { Circle().fill(color).padding(5) } }
            .frame(width: isYours ? 20 : 12, height: isYours ? 20 : 12)
            .frame(width: 20)
            .accessibilityHidden(true)
    }

    /// The line through the stops: grey behind the vehicle.
    private func track(_ stop: NavigationSheetContent.Stop) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(stop.id == stops.first?.id ? .clear : color)
            Rectangle().fill(stop.id == stops.last?.id ? .clear : color)
        }
        .frame(width: 4)
        .accessibilityHidden(true)
    }
}
