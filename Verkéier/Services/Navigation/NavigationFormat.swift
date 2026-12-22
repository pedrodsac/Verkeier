import Foundation

/// How navigation writes distances and times.
nonisolated struct NavigationFormat: Sendable {
    var usesMiles = false
    var locale = Locale.current
    var timeZone = TimeZone.current

    /// Rounded so the number changes calmly. Nil when the rider is nearly there
    /// and a distance no longer helps.
    func distance(_ meters: Double) -> String? {
        guard meters >= 20 else { return nil }
        return format(meters, width: .abbreviated)
    }

    /// A length that never disappears, such as the length of a walk.
    func length(_ meters: Double) -> String { format(max(10, meters), width: .abbreviated) }

    /// The same distance with its unit spelled out, for VoiceOver.
    func spokenDistance(_ meters: Double) -> String? {
        guard meters >= 20 else { return nil }
        return format(meters, width: .wide)
    }

    private func format(_ meters: Double, width: Measurement<UnitLength>.FormatStyle.UnitWidth) -> String {
        let amount: Measurement<UnitLength>
        if usesMiles {
            let feet = meters * 3.280_84
            amount =
                feet < 1_000
                ? .init(value: max(50, (feet / 50).rounded() * 50), unit: .feet)
                : .init(value: (meters / 1_609.344 * 10).rounded() / 10, unit: .miles)
        } else if meters < 295 {
            amount = .init(value: (meters / 10).rounded() * 10, unit: .meters)
        } else if meters < 975 {
            amount = .init(value: (meters / 50).rounded() * 50, unit: .meters)
        } else {
            amount = .init(value: (meters / 100).rounded() / 10, unit: .kilometers)
        }
        return amount.formatted(
            .measurement(width: width, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1)))
                .locale(locale)
        )
    }

    func clock(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    /// "55 min" or "1 h 5 min", rounded up as everywhere in the app.
    func duration(_ seconds: TimeInterval) -> String {
        let minutes = DurationDisplay.minutes(seconds, rounding: .up) ?? 0
        guard minutes >= 60 else { return text(NavigationText.minutes(minutes)) }
        return text(.init("\(minutes / 60) h \(minutes % 60) min", table: "Navigation"))
    }

    func text(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
