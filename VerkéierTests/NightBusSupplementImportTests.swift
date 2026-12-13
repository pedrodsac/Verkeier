import Foundation
import MobiliteitKit
import Testing
import ZIPFoundation
@testable import Verkeier

@Suite("Night-bus supplement import", .serialized)
struct NightBusSupplementImportTests {
    private let relay = URL(string: "https://relay.test")!

    @Test("The first refresh installs the national feed with the night lines and keeps the national archive")
    func installsSupplementWithNationalFeed() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = try SupplementStub.session(supplement: .published(version: "v1"))
        let service = MobiliteitGTFSService(session: session, directory: directory, supplementBaseURL: relay)

        #expect(await service.refreshIfNeeded(force: true).isReady)
        #expect(await service.searchStops(query: "Central").map(\.id) == ["central"])
        #expect(await service.searchStops(query: "Village").map(\.id) == ["lnb:village"])
        let lines = await service.routes(for: try #require(await service.searchStops(query: "Central").first))
        #expect(Set(lines.map(\.shortName)) == ["16", "LNB NA"])
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("national-gtfs.zip").path))
        #expect(try installedMetadata(in: directory).supplementVersion == "v1")
    }

    @Test("A new supplement re-imports the kept national archive without downloading it again")
    func newSupplementReimportsKeptArchive() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try SupplementStub.session(supplement: .published(version: "v1"))
        _ = await MobiliteitGTFSService(session: first, directory: directory, supplementBaseURL: relay)
            .refreshIfNeeded(force: true)
        let firstDatabase = try installedMetadata(in: directory).databaseFilename

        let second = try SupplementStub.session(supplement: .published(version: "v2"))
        let service = MobiliteitGTFSService(session: second, directory: directory, supplementBaseURL: relay)
        #expect(await service.refreshIfNeeded(force: true).isReady)
        #expect(!SupplementStub.requestedPaths.contains("/national.zip"))
        let metadata = try installedMetadata(in: directory)
        #expect(metadata.supplementVersion == "v2")
        #expect(metadata.databaseFilename != firstDatabase)
        #expect(await service.searchStops(query: "Village").map(\.id) == ["lnb:village"])

        // Nothing changed: no download and no new generation.
        #expect(await service.refreshIfNeeded(force: true).isReady)
        #expect(try installedMetadata(in: directory).databaseFilename == metadata.databaseFilename)
    }

    @Test("Without a published supplement the national feed installs on its own")
    func unpublishedSupplementInstallsNationalOnly() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = try SupplementStub.session(supplement: .unavailable)
        let service = MobiliteitGTFSService(session: session, directory: directory, supplementBaseURL: relay)
        #expect(await service.refreshIfNeeded(force: true).isReady)
        #expect(await service.searchStops(query: "Village").isEmpty)
        #expect(try installedMetadata(in: directory).supplementVersion == nil)
    }

    @Test("A supplement that cannot be imported is skipped, not fatal")
    func brokenSupplementIsSkipped() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = try SupplementStub.session(supplement: .broken)
        let service = MobiliteitGTFSService(session: session, directory: directory, supplementBaseURL: relay)
        #expect(await service.refreshIfNeeded(force: true).isReady)
        #expect(await service.searchStops(query: "Central").map(\.id) == ["central"])
        #expect(await service.searchStops(query: "Village").isEmpty)
        #expect(try installedMetadata(in: directory).supplementVersion == nil)
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("NightBus-\(UUID().uuidString)")
    }

    private func installedMetadata(in directory: URL) throws -> StoredMetadata {
        try JSONDecoder().decode(StoredMetadata.self, from: Data(contentsOf: directory.appendingPathComponent("metadata.json")))
    }

    private struct StoredMetadata: Decodable {
        let databaseFilename: String?
        let supplementVersion: String?
    }
}

/// Serves the data.public.lu catalogue, a national archive, and the relay's supplement routes.
private nonisolated final class SupplementStub: URLProtocol, @unchecked Sendable {
    enum Supplement { case published(version: String), unavailable, broken }

    nonisolated(unsafe) static var responses: [String: (Int, Data)] = [:]
    nonisolated(unsafe) static var requestedPaths: [String] = []

    static func session(supplement: Supplement) throws -> URLSession {
        requestedPaths = []
        let catalogue = #"{"resources":[{"id":"national-1","title":"GTFS archive","url":"https://data.test/national.zip","format":"zip"}]}"#
        responses = [
            "data.public.lu": (200, Data(catalogue.utf8)),
            "/national.zip": (200, try archive(nationalFiles)),
        ]
        switch supplement {
        case .published(let version):
            let info = NightBusSupplementInfo(
                version: version, generatedAt: "2026-12-13T12:00:00Z", firstNight: "2099-01-01",
                lastNight: "2099-01-01", lines: ["LNB NA"], trips: 1
            )
            responses["/supplement/night-bus.json"] = (200, try JSONEncoder().encode(info))
            responses["/supplement/night-bus.zip"] = (200, try archive(supplementFiles))
        case .unavailable:
            responses["/supplement/night-bus.json"] = (503, Data(#"{"error":"not configured"}"#.utf8))
        case .broken:
            let info = NightBusSupplementInfo(
                version: "broken", generatedAt: "2026-12-13T12:00:00Z", firstNight: nil, lastNight: nil,
                lines: [], trips: 0
            )
            responses["/supplement/night-bus.json"] = (200, try JSONEncoder().encode(info))
            responses["/supplement/night-bus.zip"] = (200, Data("not a zip".utf8))
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SupplementStub.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        Self.requestedPaths.append(url.path())
        let key = url.host() == "data.public.lu" ? "data.public.lu" : url.path()
        let (status, body) = Self.responses[key] ?? (404, Data())
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static let nationalFiles = [
        "agency.txt": "agency_id,agency_name,agency_url,agency_timezone\nop,Operator,https://example.com,Europe/Luxembourg\n",
        "calendar_dates.txt": "service_id,date,exception_type\nservice,20990101,1\n",
        "routes.txt": "route_id,agency_id,route_short_name,route_type\nr,op,16,3\n",
        "stops.txt": "stop_id,stop_name,stop_lat,stop_lon\ncentral,Central,49.6,6.1\ngare,Gare,49.61,6.1\n",
        "trips.txt": "route_id,service_id,trip_id\nr,service,trip\n",
        "stop_times.txt": "trip_id,arrival_time,departure_time,stop_id,stop_sequence\n"
            + "trip,08:00:00,08:00:00,central,1\ntrip,08:10:00,08:10:00,gare,2\n",
    ]

    private static let supplementFiles = [
        "agency.txt": "agency_id,agency_name,agency_url,agency_timezone\nlnb:cna,Commune de Niederanven,https://example.com,Europe/Luxembourg\n",
        "calendar_dates.txt": "service_id,date,exception_type\nlnb:night,20990101,1\n",
        "routes.txt": "route_id,agency_id,route_short_name,route_type,route_desc\nlnb:lnb-na,lnb:cna,LNB NA,3,Late Night Bus\n",
        "stops.txt": "stop_id,stop_name,stop_lat,stop_lon\ncentral,Central,49.6,6.1\nlnb:village,Village,49.65,6.25\n",
        "trips.txt": "route_id,service_id,trip_id,trip_headsign\nlnb:lnb-na,lnb:night,lnb:lnb-na:1,Village\n",
        "stop_times.txt": "trip_id,arrival_time,departure_time,stop_id,stop_sequence\n"
            + "lnb:lnb-na:1,24:25:00,24:25:00,central,1\nlnb:lnb-na:1,24:50:00,24:50:00,lnb:village,2\n",
    ]

    private static func archive(_ files: [String: String]) throws -> Data {
        let archive = try Archive(accessMode: .create)
        for (path, text) in files {
            let data = Data(text.utf8)
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate) {
                position, size in data.subdata(in: Int(position)..<(Int(position) + size))
            }
        }
        return try #require(archive.data)
    }
}
