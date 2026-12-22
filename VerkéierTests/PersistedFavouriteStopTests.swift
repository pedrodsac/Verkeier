import Foundation
import SwiftData
import Testing

@testable import Verkeier

@MainActor
struct PersistedFavouriteStopTests {
    @Test("Display order puts unnumbered legacy favourites first, then by position")
    func displayOrderSortsLegacyThenPosition() throws {
        let container = try ModelContainer(
            for: PersistedFavouriteStop.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let base = Date(timeIntervalSince1970: 1_000)
        context.insert(PersistedFavouriteStop(stop: makeStop("c"), sortOrder: 1, createdAt: base))
        context.insert(PersistedFavouriteStop(stop: makeStop("legacy-new"), createdAt: base.addingTimeInterval(20)))
        context.insert(PersistedFavouriteStop(stop: makeStop("b"), sortOrder: 0, createdAt: base.addingTimeInterval(30)))
        context.insert(PersistedFavouriteStop(stop: makeStop("legacy-old"), createdAt: base.addingTimeInterval(10)))
        try context.save()

        let fetched = try context.fetch(FetchDescriptor(sortBy: PersistedFavouriteStop.displayOrder))
        #expect(fetched.map(\.stopId) == ["legacy-old", "legacy-new", "b", "c"])
    }

    @Test("Applying an order numbers favourites to follow it")
    func applyOrderFollowsStopIDs() {
        let favourites = ["a", "b", "c"].map { PersistedFavouriteStop(stop: makeStop($0)) }

        PersistedFavouriteStop.applyOrder(["c", "a", "b"], to: favourites)

        #expect(favourites.map(\.sortOrder) == [1, 2, 0])
    }

    @Test("Favourites missing from the order keep their relative order at the end")
    func applyOrderKeepsUnlistedAtEnd() {
        let favourites = ["a", "b", "c", "d"].map { PersistedFavouriteStop(stop: makeStop($0)) }

        PersistedFavouriteStop.applyOrder(["d", "b"], to: favourites)

        let ordered = favourites.sorted { ($0.sortOrder ?? 0) < ($1.sortOrder ?? 0) }.map(\.stopId)
        #expect(ordered == ["d", "b", "a", "c"])
    }

    @Test("Replacing the stop keeps the look, position and creation date")
    func replaceStopKeepsCustomisation() {
        let createdAt = Date(timeIntervalSince1970: 5_000)
        let favourite = PersistedFavouriteStop(
            stop: makeStop("old", gtfsStopID: "gtfs-old"),
            boardFilter: TransitBoardFilter(),
            sortOrder: 3,
            createdAt: createdAt
        )
        favourite.displayLabel = "Work"
        favourite.colorHex = "#FF453A"
        favourite.iconName = "briefcase.fill"
        favourite.replaceLabels(with: ["Weekdays"])

        favourite.replaceStop(with: makeStop("new", hafasStationIDs: ["200405060"]))

        #expect(favourite.stopId == "new")
        #expect(favourite.stop.name == "Stop new")
        #expect(favourite.stop.gtfsStopID == nil)
        #expect(favourite.stop.hafasStationIDs == ["200405060"])
        #expect(favourite.stop.platformIds == ["new"])
        #expect(favourite.boardFilterData == nil)
        #expect(favourite.displayLabel == "Work")
        #expect(favourite.colorHex == "#FF453A")
        #expect(favourite.iconName == "briefcase.fill")
        #expect(favourite.labels == ["Weekdays"])
        #expect(favourite.sortOrder == 3)
        #expect(favourite.createdAt == createdAt)
    }

    @Test("A name that was just the old stop's name follows the new stop")
    func replaceStopUpdatesDefaultLabel() {
        let old = makeStop("old")
        let favourite = PersistedFavouriteStop(stop: old)
        favourite.displayLabel = old.displayName

        let new = makeStop("new")
        favourite.replaceStop(with: new)

        #expect(favourite.displayLabel == new.displayName)
    }

    @Test("A station identifier with a comma in the stop's name survives saving")
    func identifiersKeepTheirCommas() {
        let gare = "A=1@O=Luxembourg, Gare Centrale routière@X=6133025@Y=49599879@U=82@L=300034009@"
        let saved = PersistedFavouriteStop(stop: makeStop("hafas:\(gare)", hafasStationIDs: [gare])).stop

        #expect(saved.hafasStationIDs == [gare])
        #expect(saved.liveStationID == gare)
        #expect(saved.platformIds == ["hafas:\(gare)"])
    }

    @Test("Several saved identifiers stay separate")
    func severalIdentifiersStaySeparate() {
        let ids = ["A=1@O=Luxembourg, Hamilius@L=200405020@", "200405021", "A=1@O=Esch, Rue A, B@L=1@", "200405022"]
        let favourite = PersistedFavouriteStop(stop: makeStop("a", hafasStationIDs: ids))

        #expect(favourite.stop.hafasStationIDs == ids)
    }

    @Test("Favourites saved by earlier versions get their full identifiers back")
    func earlierFavouritesAreRepaired() {
        let favourite = PersistedFavouriteStop(stop: makeStop("a"))
        favourite.hafasStationIDsRawValue = "A=1@O=Luxembourg, Hamilius@L=200405020@"
        #expect(favourite.stop.liveStationID == "A=1@O=Luxembourg, Hamilius@L=200405020@")

        // Removed and saved again from its cut copy, which had lost the space.
        favourite.hafasStationIDsRawValue = "A=1@O=Luxembourg,Hamilius@L=200405020@"
        #expect(favourite.stop.liveStationID == "A=1@O=Luxembourg,Hamilius@L=200405020@")
    }

    @Test("Favourites without a station identifier keep using the timetable one")
    func missingIdentifiersFallBack() {
        let favourite = PersistedFavouriteStop(stop: makeStop("000200405020", gtfsStopID: "000200405020"))
        #expect(favourite.stop.hafasStationIDs.isEmpty)
        #expect(favourite.stop.liveStationID == "000200405020")

        favourite.platformIdsRawValue = nil
        favourite.hafasStationIDsRawValue = nil
        #expect(favourite.stop.platformIds == ["000200405020"])
        #expect(favourite.stop.hafasStationIDs.isEmpty)
    }

    private func makeStop(_ id: String, gtfsStopID: String? = nil, hafasStationIDs: [String] = []) -> Stop {
        Stop(
            id: id,
            name: "Stop \(id)",
            location: LocationPoint(latitude: 49.6, longitude: 6.13),
            modes: [.bus],
            dataSource: .gtfs,
            gtfsStopID: gtfsStopID,
            hafasStationIDs: hafasStationIDs
        )
    }
}
