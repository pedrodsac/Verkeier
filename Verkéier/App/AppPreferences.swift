import CoreLocation
import Observation
import SwiftUI

enum AppearancePreference: String, Codable, CaseIterable, Identifiable {
    case system, light, dark

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum DistanceUnitPreference: String, Codable, CaseIterable, Identifiable {
    case metric, imperial

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .metric: "Metric (km)"
        case .imperial: "Imperial (mi)"
        }
    }
}

@Observable
final class AppPreferences {
    nonisolated static let shared = AppPreferences()

    private let defaults: UserDefaults

    var appearance: AppearancePreference {
        didSet { saveString(appearance.rawValue, forKey: Keys.appearance) }
    }

    var distanceUnit: DistanceUnitPreference {
        didSet { saveString(distanceUnit.rawValue, forKey: Keys.distanceUnit) }
    }

    var includedRouteModes: Set<TransportMode> {
        didSet { defaults.set(includedRouteModes.map(\.rawValue).sorted(), forKey: Keys.includedRouteModes) }
    }

    var avoidTightTransfers: Bool {
        didSet { defaults.set(avoidTightTransfers, forKey: Keys.avoidTightTransfers) }
    }

    /// Plan on static GTFS only: no live departures/delays/cancellations, and a
    /// 15-minute minimum transfer buffer.
    var offlineMode: Bool {
        didSet { defaults.set(offlineMode, forKey: Keys.offlineMode) }
    }

    var showBikeShareStations: Bool {
        didSet { defaults.set(showBikeShareStations, forKey: Keys.showBikeShareStations) }
    }

    var showBusStops: Bool {
        didSet { defaults.set(showBusStops, forKey: Keys.showBusStops) }
    }

    var showTramStops: Bool {
        didSet { defaults.set(showTramStops, forKey: Keys.showTramStops) }
    }

    var showTrainStations: Bool {
        didSet { defaults.set(showTrainStations, forKey: Keys.showTrainStations) }
    }

    var showTrainLines: Bool {
        didSet { defaults.set(showTrainLines, forKey: Keys.showTrainLines) }
    }

    var showTramLines: Bool {
        didSet { defaults.set(showTramLines, forKey: Keys.showTramLines) }
    }

    /// The network lines the map draws, whether or not a route is shown.
    var networkLineModes: Set<TransportMode> {
        var modes: Set<TransportMode> = []
        if showTrainLines { modes.insert(.train) }
        if showTramLines { modes.insert(.tram) }
        return modes
    }

    var defaultReminderLeadTimeMinutes: Int {
        didSet { defaults.set(defaultReminderLeadTimeMinutes, forKey: Keys.defaultReminderLeadTime) }
    }

    static let reminderLeadTimeOptions = [5, 10, 15, 20]

    /// The moments navigation announces with a sound and a vibration.
    var navigationAlerts: Set<NavigationAlert.Kind> {
        didSet { defaults.set(navigationAlerts.map(\.rawValue).sorted(), forKey: Keys.navigationAlerts) }
    }

    var navigationKeepsScreenOn: Bool {
        didSet { defaults.set(navigationKeepsScreenOn, forKey: Keys.navigationKeepsScreenOn) }
    }

    var navigationTurnsMap: Bool {
        didSet { defaults.set(navigationTurnsMap, forKey: Keys.navigationTurnsMap) }
    }

    init(defaults: UserDefaults = SharedTransitDataStore.userDefaults) {
        self.defaults = defaults
        appearance = AppearancePreference(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        distanceUnit = DistanceUnitPreference(rawValue: defaults.string(forKey: Keys.distanceUnit) ?? "") ?? .metric
        if let savedModes = defaults.stringArray(forKey: Keys.includedRouteModes) {
            includedRouteModes = Set(savedModes.compactMap(TransportMode.init(rawValue:)))
        } else {
            // The old preference only affected ranking, so preserve inclusion of every mode.
            includedRouteModes = Set(RoutePlannerFilters.selectableModes)
        }
        avoidTightTransfers = defaults.bool(forKey: Keys.avoidTightTransfers)
        offlineMode = defaults.bool(forKey: Keys.offlineMode)
        showBikeShareStations = Self.savedBool(
            forKey: Keys.showBikeShareStations,
            defaults: defaults
        )
        showBusStops = Self.savedBool(forKey: Keys.showBusStops, defaults: defaults)
        showTramStops = Self.savedBool(forKey: Keys.showTramStops, defaults: defaults)
        showTrainStations = Self.savedBool(forKey: Keys.showTrainStations, defaults: defaults)
        showTrainLines = Self.savedBool(forKey: Keys.showTrainLines, defaults: defaults)
        showTramLines = Self.savedBool(forKey: Keys.showTramLines, defaults: defaults)
        let saved = defaults.integer(forKey: Keys.defaultReminderLeadTime)
        defaultReminderLeadTimeMinutes = saved > 0 ? saved : 5
        navigationAlerts =
            defaults.stringArray(forKey: Keys.navigationAlerts)
            .map { Set($0.compactMap(NavigationAlert.Kind.init(rawValue:))) } ?? Set(NavigationAlert.Kind.allCases)
        navigationKeepsScreenOn = Self.savedBool(forKey: Keys.navigationKeepsScreenOn, defaults: defaults)
        navigationTurnsMap = Self.savedBool(forKey: Keys.navigationTurnsMap, defaults: defaults)
    }

    var defaultRouteFilters: RoutePlannerFilters {
        RoutePlannerFilters(
            includedModes: includedRouteModes,
            avoidTightTransfers: avoidTightTransfers
        )
    }

    func formattedDistance(_ meters: CLLocationDistance) -> String {
        switch distanceUnit {
        case .metric:
            if meters < 1000 { return "\(Int(meters.rounded())) m" }
            return String(format: "%.1f km", meters / 1000)
        case .imperial:
            let feet = meters * 3.28084
            if feet < 528 { return "\(Int(feet.rounded())) ft" }
            return String(format: "%.1f mi", meters / 1609.344)
        }
    }

    func formattedWalkingMinutes(for meters: CLLocationDistance) -> String {
        let minutes = DurationDisplay.minutes(meters / 1.33, rounding: .up) ?? 1
        return "\(minutes) min"
    }

    private func saveString(_ value: String, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    private static func savedBool(forKey key: String, defaults: UserDefaults) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }

    private enum Keys {
        static let appearance = "AppPreferences.appearance"
        static let distanceUnit = "AppPreferences.distanceUnit"
        static let includedRouteModes = "AppPreferences.includedRouteModes"
        static let avoidTightTransfers = "AppPreferences.avoidTightTransfers"
        static let offlineMode = "AppPreferences.offlineMode"
        static let showBikeShareStations = "AppPreferences.showBikeShareStations"
        static let showBusStops = "AppPreferences.showBusStops"
        static let showTramStops = "AppPreferences.showTramStops"
        static let showTrainStations = "AppPreferences.showTrainStations"
        static let showTrainLines = "AppPreferences.showTrainLines"
        static let showTramLines = "AppPreferences.showTramLines"
        static let defaultReminderLeadTime = "AppPreferences.defaultReminderLeadTime"
        static let navigationAlerts = "AppPreferences.navigationAlerts"
        static let navigationKeepsScreenOn = "AppPreferences.navigationKeepsScreenOn"
        static let navigationTurnsMap = "AppPreferences.navigationTurnsMap"
    }
}
