import Foundation
import Testing
@testable import Verkeier

struct NetworkMapTests {
    private var allMaps: [NetworkMap] { NetworkMap.networks + NetworkMap.hubs }

    @Test func idsAreUnique() {
        let ids = allMaps.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func everyMapUsesHTTPS() {
        for map in allMaps {
            #expect(map.url.scheme == "https", "\(map.id)")
        }
    }

    @Test func pdfMapsAreHostedByMobiliteit() {
        for map in allMaps where map.isPDF {
            #expect(map.url.host() == "www.mobiliteit.lu", "\(map.id)")
            #expect(map.url.pathExtension == "pdf", "\(map.id)")
        }
    }

    @Test func hubsAreAllPDFs() {
        #expect(NetworkMap.hubs.allSatisfy { $0.isPDF })
    }

    @Test(arguments: [
        ("fr", "/fr/"),
        ("lb", "/fr/"),
        ("de", "/de/"),
        ("en", "/en/"),
        ("it", "/en/"),
    ])
    func catalogPageMatchesLanguage(identifier: String, expectedPrefix: String) {
        let url = NetworkMap.catalogPageURL(for: Locale(identifier: identifier))
        #expect(url.path().hasPrefix(expectedPrefix))
    }
}
