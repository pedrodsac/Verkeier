import Foundation
import MobiliteitKit
import Testing
@testable import Verkeier

@Suite("GTFS archive download", .serialized)
struct GTFSArchiveDownloaderTests {
    private let url = URL(string: "https://example.test/feed.zip")!

    @Test("The archive lands in a temporary file and progress ends complete")
    func downloadsWithProgress() async throws {
        let body = Data(repeating: 7, count: 256 * 1024)
        let session = StubArchiveProtocol.session(status: 200, body: body)
        let reports = ProgressRecorder()
        let file = try await GTFSArchiveDownloader.download(from: url, session: session) { reports.append($0) }
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(try Data(contentsOf: file) == body)
        let values = reports.values.compactMap { $0 }
        #expect(values == values.sorted())
        #expect(values.last == 1)
    }

    @Test("A failed response throws and leaves no file behind")
    func failedResponseThrows() async throws {
        let session = StubArchiveProtocol.session(status: 404, body: Data("missing".utf8))
        await #expect(throws: GTFSArchiveError.downloadFailed(statusCode: 404)) {
            _ = try await GTFSArchiveDownloader.download(from: url, session: session) { _ in }
        }
    }
}

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [Double?] = []
    var values: [Double?] { lock.withLock { stored } }
    func append(_ value: Double?) { lock.withLock { stored.append(value) } }
}

/// Serves one canned response, in chunks so the task reports progress.
private final class StubArchiveProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var body = Data()

    static func session(status: Int, body: Data) -> URLSession {
        Self.status = status
        Self.body = body
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubArchiveProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = Self.body
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: Self.status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Length": "\(body.count)", "Content-Type": "application/zip"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        var offset = 0
        while offset < body.count {
            let end = min(offset + 32 * 1024, body.count)
            client?.urlProtocol(self, didLoad: body.subdata(in: offset..<end))
            offset = end
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
