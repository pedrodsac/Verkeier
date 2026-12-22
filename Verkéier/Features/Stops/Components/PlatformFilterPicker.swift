import SwiftUI

/// Filters a stop's departures to one platform.
struct PlatformFilterPicker: View {
    let platforms: [String]
    let selectedPlatform: String?
    let selectPlatform: (String?) -> Void

    /// Segmented controls get cramped past this many platforms, so switch to a menu.
    private static let maximumSegmentedPlatforms = 6

    /// Whether this many platforms are shown as a menu rather than segments.
    static func usesMenu(platformCount: Int) -> Bool {
        platformCount > maximumSegmentedPlatforms
    }

    var body: some View {
        if !platforms.isEmpty {
            picker
                .accessibilityLabel("Platform filter")
        }
    }

    @ViewBuilder
    private var picker: some View {
        if Self.usesMenu(platformCount: platforms.count) {
            basePicker.pickerStyle(.menu).frame(maxWidth: .infinity, alignment: .leading)
        } else {
            basePicker.pickerStyle(.segmented)
        }
    }

    private var basePicker: some View {
        Picker(
            "Platform",
            selection: Binding(
                get: { selectedPlatform ?? "" },
                set: { selectPlatform($0.isEmpty ? nil : $0) }
            )
        ) {
            Text("All").tag("")
            ForEach(platforms, id: \.self) { platform in
                Text(platform).tag(platform)
            }
        }
    }
}
