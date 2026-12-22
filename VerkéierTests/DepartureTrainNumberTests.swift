import Foundation
import MobiliteitKit
import Testing

@testable import Verkeier

struct DepartureTrainNumberTests {
    @Test(arguments: [
        ("02800", "2800"),
        (" 1234 ", "1234"),
        ("88500", "88500"),
        ("0", "0"),
    ])
    func displayTrainNumberDropsLeadingZeros(raw: String, expected: String) {
        #expect(Departure.displayTrainNumber(raw) == expected)
    }

    @Test(arguments: [nil, "", "   "] as [String?])
    func displayTrainNumberIsNilWhenEmpty(raw: String?) {
        #expect(Departure.displayTrainNumber(raw) == nil)
    }

    @Test func liveTrainDepartureCarriesItsNumber() throws {
        let departure = try map(productClass: 4, trainNumber: "06712")
        #expect(departure?.trainNumber == "6712")
    }

    @Test func liveBusDepartureHasNoTrainNumber() throws {
        let departure = try map(productClass: 32, trainNumber: "123")
        #expect(departure?.trainNumber == nil)
    }

    @Test(arguments: [
        (#"{"name":"RB 4715","line":"RB","catOut":"RB","cls":"4"}"#, "RB", "4715"),
        (#"{"name":"TER88611","line":"TER","catOut":"TER","cls":"4"}"#, "TER", "88611"),
        (#"{"name":"TER88743","catOut":"TER","cls":"4"}"#, "TER", "88743"),
    ])
    func liveTrainNumberIsReadFromTheProductName(product: String, line: String, number: String) throws {
        let source = try decode(product: product)
        #expect(HafasDepartureReading.lineName(of: source) == line)
        #expect(HafasDepartureReading.trainNumber(of: source) == number)
    }

    @Test func busNamesNeverYieldATrainNumber() throws {
        let source = try decode(product: #"{"name":"Bus 16","line":"16","catOut":"Bus","cls":"32"}"#)
        #expect(HafasDepartureReading.trainNumber(of: source) == nil)
    }

    @Test func badgeNamesJoinTheLineAndNumber() {
        let departure = Departure(
            id: "d",
            stopId: "s",
            lineName: "IC",
            destination: "Troisvierges",
            scheduledDeparture: .now,
            trainNumber: "2104",
            dataSource: .gtfs
        )
        #expect(departure.badgeName == "IC 2104")
        var leg = RoutePlan.Leg(
            id: "l",
            mode: .train,
            transportKind: .transit,
            routeName: "IC",
            origin: LocationPoint(latitude: 49.6, longitude: 6.13),
            destination: LocationPoint(latitude: 49.9, longitude: 6.0)
        )
        #expect(leg.badgeName == "IC")
        leg.trainNumber = "2104"
        #expect(leg.badgeName == "IC 2104")
    }

    @Test func offlineScheduleKeepsTheTrainNumber() {
        let scheduled = OfflineScheduleDeparture(
            id: "gtfs",
            lineName: "RE",
            destination: "Troisvierges",
            departureDate: .now,
            platform: nil,
            mode: .train,
            trainNumber: "3812"
        )
        #expect(Departure(scheduled: scheduled, stopID: "stop").trainNumber == "3812")
    }

    private func decode(product: String) throws -> HafasDeparture {
        let json = """
            {"Product":\(product),"stopExtId":"origin","direction":"Somewhere","time":"08:05:00","date":"2026-12-21"}
            """
        return try JSONDecoder().decode(HafasDeparture.self, from: Data(json.utf8))
    }

    private func map(productClass: Int, trainNumber: String) throws -> Departure? {
        let json = """
            {"JourneyDetailRef":{"ref":"journey"},"Product":{"line":"RE","cls":"\(productClass)"},
            "stopExtId":"origin","direction":"Troisvierges","time":"08:05:00","date":"2026-12-21",
            "trainNumber":"\(trainNumber)"}
            """
        let source = try JSONDecoder().decode(HafasDeparture.self, from: Data(json.utf8))
        let stop = Stop(
            id: "origin",
            name: "Luxembourg, Gare Centrale",
            location: LocationPoint(latitude: 49.6, longitude: 6.13),
            dataSource: .mock
        )
        return MobiliteitLiveTransitService(proxyURL: nil).map(source, stop: stop, updatedAt: .now)
    }
}
