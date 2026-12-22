import Foundation
import Testing

/// What navigation needs from `Info.plist`. Without the background mode, asking
/// for background location ends the app.
struct InfoPlistTests {
    private static let url = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Verkéier/Info.plist")

    @Test(.enabled(if: FileManager.default.fileExists(atPath: url.path(percentEncoded: false))))
    func navigationMayUseLocationInTheBackground() throws {
        let data = try Data(contentsOf: Self.url)
        let plist = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let modes = try #require(plist["UIBackgroundModes"] as? [String])
        #expect(modes.contains("location"))
        // Without its purpose, iOS never asks for the precise position.
        let purposes = try #require(plist["NSLocationTemporaryUsageDescriptionDictionary"] as? [String: String])
        #expect(purposes["Navigation"]?.isEmpty == false)
    }
}
