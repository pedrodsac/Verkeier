import SwiftUI
import WidgetKit

@main
struct VerkéierWatchWidgets: WidgetBundle {
    var body: some Widget {
        NextDepartureComplication()
    }
}

/// The next departures from a favourite stop on the watch face.
struct NextDepartureComplication: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: WatchComplicationStore.nextDepartureKind,
            intent: NextDepartureIntent.self,
            provider: NextDepartureProvider()
        ) { entry in
            NextDepartureComplicationView(entry: entry)
        }
        .configurationDisplayName("Next Departure")
        .description("The next departures from a favourite stop.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

#Preview(as: .accessoryRectangular) {
    NextDepartureComplication()
} timeline: {
    NextDepartureEntry(
        date: .now,
        stop: WatchPreviewData.favourites.first,
        content: .departures(WatchPreviewData.departures())
    )
    NextDepartureEntry(date: .now, stop: nil, content: .noFavourites)
}

#Preview(as: .accessoryCircular) {
    NextDepartureComplication()
} timeline: {
    NextDepartureEntry(
        date: .now,
        stop: WatchPreviewData.favourites.first,
        content: .departures(WatchPreviewData.departures())
    )
}
