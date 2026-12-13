import SwiftUI

/// The watch's mode colours and symbols. They match the iPhone app's
/// `TransportModeStyle`: train red, tram orange, bus blue.
extension WatchRoute.Mode {
    var symbolName: String {
        switch self {
        case .walk: "figure.walk"
        case .bike: "bicycle"
        case .bus: "bus.fill"
        case .tram: "tram.fill"
        case .train: "train.side.front.car"
        case .funicular: "cablecar.fill"
        case .transit: "tram.fill.tunnel"
        }
    }

    var tint: Color {
        switch self {
        case .walk: .green
        case .bike: .teal
        case .bus: .blue
        case .tram: .orange
        case .train: .red
        case .funicular: .purple
        case .transit: .gray
        }
    }

    var spokenName: String {
        switch self {
        case .walk: "Walk"
        case .bike: "Bike"
        case .bus: "Bus"
        case .tram: "Tram"
        case .train: "Train"
        case .funicular: "Funicular"
        case .transit: "Transit"
        }
    }

    init(lineKind: LineKind?) {
        switch lineKind {
        case .bus: self = .bus
        case .tram: self = .tram
        case .train: self = .train
        case nil: self = .transit
        }
    }
}

/// Live-state colours shared by boards and the route.
enum DelayStyle {
    static func color(delayMinutes: Int?, isCancelled: Bool) -> Color {
        if isCancelled { return .red }
        guard let delayMinutes else { return .secondary }
        if delayMinutes >= 3 { return .orange }
        return .green
    }
}
