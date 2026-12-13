import Foundation

/// A network or station map published by mobiliteit.lu.
///
/// The PDF links point at files mobiliteit.lu lists on its "Network and station maps" page.
/// They change whenever a new map takes effect, so ``NetworkMap/catalogPageURL(for:)`` stays
/// available as the always-current fallback.
struct NetworkMap: Identifiable, Sendable {
    enum Kind: Hashable, Sendable {
        /// A PDF hosted by mobiliteit.lu.
        case pdf
        /// An interactive map on another website.
        case externalSite(host: String)
    }

    let id: String
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource?
    let kind: Kind
    let url: URL

    var isPDF: Bool { kind == .pdf }
}

extension NetworkMap {
    // TODO: These URLs mirror mobiliteit.lu's maps page as of December 2026. There is no
    // machine-readable index of the maps, so refresh this list when new maps are published.
    private static let uploads = "https://www.mobiliteit.lu/wp-content/uploads/"

    private static func pdf(
        _ id: String,
        _ title: LocalizedStringResource,
        _ subtitle: LocalizedStringResource? = nil,
        path: String
    ) -> Self {
        Self(id: id, title: title, subtitle: subtitle, kind: .pdf, url: URL(string: uploads + path)!)
    }

    static let networks: [Self] = [
        pdf(
            "national",
            "National public transport network",
            "Buses, trains and tram, 2027",
            path: "2026/12/plan-reseau-national-2027-sans-traits-de-coupe.pdf"
        ),
        pdf(
            "luxembourg-city",
            "Luxembourg City bus and tram network",
            "Schematic map, February 2026",
            path: "2026/11/Plan-Schematique-2026-01-09-Fevrier-2026.pdf"
        ),
        pdf(
            "southern-region",
            "Southern Region bus network",
            "TICE, January 2026",
            path: "2026/11/Plan_Reseau_Region_Sud_20260104_Carte.pdf"
        ),
        Self(
            id: "rail",
            title: "National rail network",
            subtitle: nil,
            kind: .externalSite(host: "cfl.lu"),
            url: URL(string: "https://www.cfl.lu/en-gb/network")!
        ),
        Self(
            id: "cross-border",
            title: "Cross-border bus network",
            subtitle: nil,
            kind: .externalSite(host: "remix.com"),
            url: URL(string: "https://eu.remix.com/project/22928058?latlng=49.72987,6.1269,8.25")!
        ),
    ]

    static let hubs: [Self] = [
        pdf(
            "gare-centrale",
            "Gare Centrale and Gare Rocade",
            "Luxembourg City",
            path: "2026/11/20260412-Gare-Centrale-Lux_online.pdf"
        ),
        pdf(
            "hamilius",
            "Hamilius, Amélie, Monterey",
            "Luxembourg City",
            path: "2026/11/20260412-Hamilius-Monterey_online.pdf"
        ),
        pdf(
            "stareplaz",
            "Stäreplaz, Étoile",
            "Luxembourg City",
            path: "2026/11/20260412-PE-Stareplaz_online.pdf"
        ),
        pdf(
            "pfaffenthal",
            "Pfaffenthal-Kirchberg",
            "Luxembourg City",
            path: "2026/11/20251214-PE-Pfaffenthal.pdf"
        ),
        pdf(
            "luxexpo",
            "Luxexpo",
            "Luxembourg City, Kirchberg",
            path: "2026/11/20260301-PE-Luxexpo.pdf"
        ),
        pdf(
            "cents-hamm",
            "Cents-Hamm",
            "Luxembourg City",
            path: "2026/11/20251214-PE-Cents-Hamm.pdf"
        ),
        pdf(
            "lycee-bouneweg",
            "Lycée Bouneweg",
            "Luxembourg City, Bonnevoie",
            path: "2026/11/20251214-Lycee-Bouneweg.pdf"
        ),
        pdf(
            "cloche-dor",
            "Cloche d’Or",
            "Luxembourg City, Gasperich",
            path: "2026/11/20251214-PE-Cloche-dOr.pdf"
        ),
        pdf(
            "howald",
            "Howald",
            "Hesperange",
            path: "2026/11/20260115-PE-Howald.pdf"
        ),
        pdf(
            "heienhaff",
            "Héienhaff",
            "Senningerberg, Niederanven",
            path: "2026/11/20251214-PE-Heienhaff.pdf"
        ),
        pdf(
            "findel",
            "Findel Airport",
            "Findel",
            path: "2026/11/ATP-255154-Adaptations-Findel-09-25web.pdf"
        ),
        pdf(
            "bettembourg",
            "Bettembourg station",
            "Bettembourg",
            path: "2026/11/20251214-Gare-de-Bettembourg.pdf"
        ),
        pdf(
            "echternach",
            "Echternach Gare Centre",
            "Echternach",
            path: "2026/11/20251214-Gare-Echternach.pdf"
        ),
        pdf(
            "esch",
            "Esch-sur-Alzette coach station",
            "Esch-sur-Alzette",
            path: "2026/11/20260401-Gare-Esch.pdf"
        ),
        pdf(
            "ettelbruck",
            "Ettelbruck",
            "Ettelbruck",
            path: "2026/11/ATP-265509-Ettelbruck-05-2026_BAT-pour-print.pdf"
        ),
        pdf(
            "mersch",
            "Mersch station",
            "Mersch",
            path: "2026/11/20251214-Gare-Mersch.pdf"
        ),
    ]

    /// The mobiliteit.lu page listing every map, in the closest language it is published in.
    static func catalogPageURL(for locale: Locale = .current) -> URL {
        let path =
            switch locale.language.languageCode?.identifier {
            case "fr", "lb", "pt": "fr/lignes-et-plans/plans-du-reseau/"
            case "de": "de/linien-und-plaene/netz-und-bahnhofsplaene/"
            default: "en/lines-and-maps/network-and-station-maps/"
            }
        return URL(string: "https://www.mobiliteit.lu/" + path)!
    }
}
