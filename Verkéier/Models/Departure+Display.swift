import Foundation

extension Departure {
    /// A feed's train number ready to show, trimmed and without leading zeros
    /// (GTFS publishes `"02800"`); `nil` when empty.
    /// The text inside the line badge: the line, followed by the train number
    /// for a train (`"IC 2104"`).
    var badgeName: String {
        guard let trainNumber else { return lineName }
        return "\(lineName) \(trainNumber)"
    }

    nonisolated static func displayTrainNumber(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let significant = trimmed.drop { $0 == "0" }
        return significant.isEmpty ? trimmed : String(significant)
    }

    /// The vehicle kind for presentation, from the feed-provided ``mode``.
    var lineKind: LineKind? {
        switch mode {
        case .tram: .tram
        case .train: .train
        case .bus, .funicular: .bus
        default: nil
        }
    }

    var displayDestination: String {
        destination.headsignDisplayName(isTram: mode == .tram)
    }
}
