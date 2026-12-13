import Foundation

// The subset of ATP's HAFAS JSON the watch reads. MobiliteitKit decodes the
// full format on iPhone but does not build for watchOS, so this mirrors its
// handling of the response variants it has to accept: a value that is one
// object or an array, a board wrapped in `DepartureBoard` or at the root, a
// product as an object or an array, and numbers sent as strings.

/// A HAFAS list field that may hold one object or an array of them.
nonisolated struct HafasList<Element: Decodable & Sendable>: Decodable, Sendable {
    let values: [Element]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let many = try? container.decode([Element].self) {
            values = many
        } else {
            values = [try container.decode(Element.self)]
        }
    }
}

nonisolated struct HafasWatchBoardResponse: Decodable, Sendable {
    let departures: [HafasWatchDeparture]
    let errorCode: String?

    private enum CodingKeys: String, CodingKey {
        case board = "DepartureBoard"
        case departures = "Departure"
        case errorCode
    }

    init(from decoder: Decoder) throws {
        var container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.board) {
            container = try container.nestedContainer(keyedBy: CodingKeys.self, forKey: .board)
        }
        departures =
            try container.decodeIfPresent(HafasList<HafasWatchDeparture>.self, forKey: .departures)?
            .values ?? []
        errorCode = try container.decodeIfPresent(String.self, forKey: .errorCode)
    }
}

nonisolated struct HafasWatchDeparture: Decodable, Sendable {
    let name: String?
    let direction: String?
    let date: String?
    let time: String?
    let realtimeDate: String?
    let realtimeTime: String?
    let cancelled: Bool?
    let platform: String?
    let realtimePlatform: String?
    let journeyReference: String?
    let lineName: String?
    let productClass: Int?

    private enum CodingKeys: String, CodingKey {
        case name, direction, date, time, cancelled, platform
        case realtimeDate = "rtDate"
        case realtimeTime = "rtTime"
        case realtimePlatform = "rtPlatform"
        case journeyReference = "JourneyDetailRef"
        case product = "Product"
    }

    private struct Reference: Decodable { let ref: String }

    private struct Product: Decodable, Sendable {
        let line: String?
        let name: String?
        let categoryShort: String?
        let productClass: Int?

        private enum CodingKeys: String, CodingKey {
            case line, name
            case categoryShort = "catOutS"
            case productClass = "cls"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            line = try container.decodeIfPresent(String.self, forKey: .line)
            name = try container.decodeIfPresent(String.self, forKey: .name)
            categoryShort = try container.decodeIfPresent(String.self, forKey: .categoryShort)
            if let value = try? container.decodeIfPresent(Int.self, forKey: .productClass) {
                productClass = value
            } else {
                productClass = (try? container.decodeIfPresent(String.self, forKey: .productClass)).flatMap { Int($0) }
            }
        }
    }

    /// A platform is an object with `text` in ATP, plain text elsewhere.
    private struct Platform: Decodable {
        let text: String?

        private enum CodingKeys: String, CodingKey { case text }

        init(from decoder: Decoder) throws {
            if let text = try? decoder.singleValueContainer().decode(String.self) {
                self.text = text
            } else {
                text = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(String.self, forKey: .text)
            }
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        direction = try container.decodeIfPresent(String.self, forKey: .direction)
        date = try container.decodeIfPresent(String.self, forKey: .date)
        time = try container.decodeIfPresent(String.self, forKey: .time)
        realtimeDate = try container.decodeIfPresent(String.self, forKey: .realtimeDate)
        realtimeTime = try container.decodeIfPresent(String.self, forKey: .realtimeTime)
        cancelled = try container.decodeIfPresent(Bool.self, forKey: .cancelled)
        platform = (try? container.decodeIfPresent(Platform.self, forKey: .platform))?.text
        realtimePlatform = (try? container.decodeIfPresent(Platform.self, forKey: .realtimePlatform))?.text
        journeyReference = (try? container.decodeIfPresent(Reference.self, forKey: .journeyReference))?.ref
        let product = (try? container.decodeIfPresent(HafasList<Product>.self, forKey: .product))?.values.first
        lineName = product?.line ?? name ?? product?.name ?? product?.categoryShort
        productClass = product?.productClass
    }
}

nonisolated struct HafasWatchNearbyResponse: Decodable, Sendable {
    let stops: [HafasWatchStop]

    private enum CodingKeys: String, CodingKey {
        case wrapped = "stopLocationOrCoordLocation"
        case stop = "StopLocation"
    }

    private struct Wrapper: Decodable, Sendable {
        let stop: HafasWatchStop?

        private enum CodingKeys: String, CodingKey { case stop = "StopLocation" }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let wrapped = try container.decodeIfPresent([Wrapper].self, forKey: .wrapped) {
            stops = wrapped.compactMap(\.stop)
        } else {
            stops = try container.decodeIfPresent(HafasList<HafasWatchStop>.self, forKey: .stop)?.values ?? []
        }
    }
}

nonisolated struct HafasWatchStop: Decodable, Sendable {
    let id: String
    let name: String
    let distanceMeters: Int?
    let products: Int?

    private enum CodingKeys: String, CodingKey {
        case id, name, products
        case distanceMeters = "dist"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        distanceMeters = Self.flexibleInt(container, .distanceMeters)
        products = Self.flexibleInt(container, .products)
    }

    private static func flexibleInt(_ container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Int? {
        if let value = try? container.decodeIfPresent(Int.self, forKey: key) { return value }
        return (try? container.decodeIfPresent(String.self, forKey: key)).flatMap { Int($0) }
    }
}
