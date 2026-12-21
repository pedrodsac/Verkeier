import Testing
@testable import Verkeier

struct TransitNetworkLineBuilderTests {
    /// A straight east–west line at Luxembourg's latitude, about 7.2 km per 0.1°.
    private func line(
        _ id: String,
        mode: TransportMode = .train,
        from start: Double,
        to end: Double,
        latitude: Double = 49.6
    ) -> TransitNetworkLine {
        TransitNetworkLine(
            id: id,
            mode: mode,
            coordinates: [
                RouteMapCoordinate(latitude: latitude, longitude: start),
                RouteMapCoordinate(latitude: latitude, longitude: end),
            ]
        )
    }

    @Test func returnDirectionOfTheSameTrackIsDropped() {
        let lines = TransitNetworkLineBuilder.lines(from: [
            line("outbound", from: 6.0, to: 6.2),
            line("return", from: 6.2, to: 6.0),
        ])
        #expect(lines.map(\.id) == ["outbound"])
    }

    @Test func shortWorkingInsideALongerLineIsDropped() {
        let lines = TransitNetworkLineBuilder.lines(from: [
            line("short", from: 6.05, to: 6.1),
            line("full", from: 6.0, to: 6.2),
        ])
        #expect(lines.map(\.id) == ["full"])
    }

    @Test func branchThatLeavesTheSharedTrackIsKept() {
        let branch = TransitNetworkLine(
            id: "branch",
            mode: .train,
            coordinates: [
                RouteMapCoordinate(latitude: 49.6, longitude: 6.0),
                RouteMapCoordinate(latitude: 49.6, longitude: 6.05),
                RouteMapCoordinate(latitude: 49.75, longitude: 6.05),
            ]
        )
        let lines = TransitNetworkLineBuilder.lines(from: [line("main", from: 6.0, to: 6.2), branch])
        #expect(Set(lines.map(\.id)) == ["main", "branch"])
    }

    @Test func tramOnATrainCorridorIsKeptForItsOwnMode() {
        let lines = TransitNetworkLineBuilder.lines(from: [
            line("train", from: 6.0, to: 6.2),
            line("tram", mode: .tram, from: 6.05, to: 6.1),
        ])
        #expect(Set(lines.map(\.id)) == ["train", "tram"])
    }

    @Test func parallelTrackAFewMetresAwayCountsAsTheSameLine() {
        // 0.00005° of latitude is about 5.5 m.
        let lines = TransitNetworkLineBuilder.lines(from: [
            line("up", from: 6.0, to: 6.2),
            line("down", from: 6.2, to: 6.0, latitude: 49.60005),
        ])
        #expect(lines.count == 1)
    }

    @Test func shapesWithoutTwoPointsAreIgnored() {
        let point = TransitNetworkLine(
            id: "point",
            mode: .tram,
            coordinates: [RouteMapCoordinate(latitude: 49.6, longitude: 6.1)]
        )
        #expect(TransitNetworkLineBuilder.lines(from: [point]).isEmpty)
    }
}
