import AppIntents

/// A commute the rider saved in route planning, such as "Home to Work".
struct CommuteEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Commute",
        numericFormat: "\(placeholder: .int) commutes"
    )
    static let defaultQuery = CommuteEntityQuery()

    let id: String

    @Property(title: "Name")
    var name: String

    @Property(title: "Destination")
    var destination: String

    init(_ preset: RouteCommutePreset) {
        id = preset.id
        name = preset.title
        destination = preset.destination.title
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "To \(destination)",
            image: .init(systemName: "arrow.triangle.swap")
        )
    }
}

struct CommuteEntityQuery: EntityStringQuery {
    func entities(for identifiers: [CommuteEntity.ID]) async throws -> [CommuteEntity] {
        await commutes().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [CommuteEntity] {
        let name = string.normalizedForSearch
        return await commutes().filter { $0.name.normalizedForSearch.contains(name) }
    }

    func suggestedEntities() async throws -> [CommuteEntity] {
        await commutes()
    }

    @MainActor
    private func commutes() -> [CommuteEntity] {
        RoutePlannerStore.shared.commutePresets().map(CommuteEntity.init)
    }
}
