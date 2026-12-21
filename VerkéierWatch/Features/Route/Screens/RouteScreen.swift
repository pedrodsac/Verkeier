import SwiftUI

/// The route planned from the watch: what to do now, then each ride in turn.
///
/// The phone's full timeline does not fit a wrist, so the route is reduced to
/// rides (line, direction, departure, where to get off) with walks as single
/// quiet lines between them. Stops passed on the way, platforms and
/// distances stay on iPhone.
struct RouteScreen: View {
    let route: WatchRoute

    var body: some View {
        TimelineView(.periodic(from: .timelineAnchor, by: Date.countdownInterval)) { context in
            let now = context.date
            let step = route.currentStep(at: now)
            List {
                RouteNowCard(route: route, step: step, now: now)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                Section {
                    ForEach(Array(route.legs.enumerated()), id: \.element.id) { index, leg in
                        row(for: leg, isDone: index < step.legIndex)
                    }
                    RouteArrivalRow(title: route.destinationTitle, arrival: route.finalArrival)
                } footer: {
                    footer(at: now)
                }
            }
        }
        .navigationTitle(route.destinationTitle)
    }

    @ViewBuilder
    private func row(for leg: WatchRoute.Leg, isDone: Bool) -> some View {
        if leg.isTransit {
            RouteRideRow(leg: leg, isDone: isDone)
        } else if (leg.durationMinutes ?? 0) >= 1 {
            RouteWalkRow(leg: leg, isDone: isDone, namesDestination: leg.id != route.legs.last?.id)
                .listRowBackground(Color.clear)
        }
    }

    /// Says so only when the times cannot be trusted as live.
    @ViewBuilder
    private func footer(at now: Date) -> some View {
        if route.lastUpdated == nil {
            Text("Timetable times")
        } else if route.isStale(at: now) {
            Label("Open Verkéier on iPhone to update", systemImage: "exclamationmark.arrow.circlepath")
                .foregroundStyle(.orange)
        }
    }
}

#Preview("Walking to the stop") {
    NavigationStack { RouteScreen(route: WatchPreviewData.route(startingIn: -2)) }
}

#Preview("On board") {
    NavigationStack { RouteScreen(route: WatchPreviewData.route(startingIn: -10)) }
}
