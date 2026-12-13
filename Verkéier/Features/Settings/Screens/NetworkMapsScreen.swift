import SwiftUI

/// Network and station maps published by mobiliteit.lu, opened in the browser.
struct NetworkMapsScreen: View {
    var body: some View {
        List {
            Section("Networks") {
                ForEach(NetworkMap.networks) { map in
                    NetworkMapRow(map: map)
                }
            }

            Section {
                ForEach(NetworkMap.hubs) { map in
                    NetworkMapRow(map: map)
                }
            } header: {
                Text("Stations and mobility hubs")
            } footer: {
                Text("Maps are published by mobiliteit.lu and open as PDFs.")
            }

            Section {
                Link(destination: NetworkMap.catalogPageURL()) {
                    Label("All maps on mobiliteit.lu", systemImage: "safari")
                }
            }
        }
        .navigationTitle("Network maps")
        .toolbarTitleDisplayMode(.inline)
    }
}

private struct NetworkMapRow: View {
    let map: NetworkMap

    var body: some View {
        Link(destination: map.url) {
            HStack(spacing: 12) {
                Image(systemName: map.isPDF ? "map" : "safari")
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(map.title)
                        .foregroundStyle(.primary)
                    if let detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)

                Image(systemName: "arrow.up.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityHint(hint)
    }

    private var detail: String? {
        let subtitle = map.subtitle.map { String(localized: $0) }
        switch map.kind {
        case .pdf:
            return subtitle
        case .externalSite(let host):
            return [subtitle, host].compactMap(\.self).joined(separator: " · ")
        }
    }

    private var hint: Text {
        switch map.kind {
        case .pdf: Text("Opens the PDF map in the browser")
        case .externalSite(let host): Text("Opens \(host) in the browser")
        }
    }
}

#Preview {
    NavigationStack {
        NetworkMapsScreen()
    }
}
