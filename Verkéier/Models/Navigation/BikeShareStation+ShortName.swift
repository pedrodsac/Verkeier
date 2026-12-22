import Foundation

nonisolated extension BikeShareStation {
    /// "14 - #00014-KNUEDLER" as "Knuedler", to fit inside a sentence.
    var shortName: String {
        let name = displayName.replacing(/^.*#?\d{3,}\s*-\s*/, with: "").trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return displayName }
        return name == name.uppercased() ? name.capitalized : name
    }
}
