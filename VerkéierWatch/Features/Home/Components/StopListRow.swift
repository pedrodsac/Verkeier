import SwiftUI

/// A stop on the home list: its name, with how far away it is for nearby
/// stops, or its town for favourites. Departures wait for the stop's board.
struct StopListRow: View {
    let stop: WatchStop

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(stop.displayName)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            if let distance = stop.distanceMeters {
                DividedText(parts: [Self.distanceText(distance), stop.localityName].compactMap(\.self))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if let locality = stop.locality, !locality.isEmpty {
                Text(locality)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    static func distanceText(_ meters: Int) -> String {
        Measurement(value: Double(meters), unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }
}
