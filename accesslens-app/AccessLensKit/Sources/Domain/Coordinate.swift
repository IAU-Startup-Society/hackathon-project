import Foundation

/// WGS84 coordinate. The API always uses `{ "lat": …, "lon": … }` objects, never bare arrays (07 §2).
public struct Coordinate: Codable, Hashable, Sendable {
    public var lat: Double
    public var lon: Double

    public init(lat: Double, lon: Double) {
        self.lat = lat
        self.lon = lon
    }
}

/// Map viewport. Serialised as `minLon,minLat,maxLon,maxLat` for `GET /v1/places?bbox=` (07 §4.3).
public struct BoundingBox: Hashable, Sendable {
    public var minLon: Double
    public var minLat: Double
    public var maxLon: Double
    public var maxLat: Double

    public init(minLon: Double, minLat: Double, maxLon: Double, maxLat: Double) {
        self.minLon = minLon
        self.minLat = minLat
        self.maxLon = maxLon
        self.maxLat = maxLat
    }

    /// `minLon,minLat,maxLon,maxLat` — longitude first, as the API expects.
    /// Always '.' decimals and no exponent, whatever the device locale (Turkish uses ',').
    public var queryValue: String {
        [minLon, minLat, maxLon, maxLat].map(Self.format).joined(separator: ",")
    }

    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...7)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    /// Parses `minLon,minLat,maxLon,maxLat`; returns nil for malformed or out-of-range input.
    public init?(queryValue: String) {
        let parts = queryValue.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 4, let minLon = parts[0], let minLat = parts[1], let maxLon = parts[2], let maxLat = parts[3],
              (-180...180).contains(minLon), (-180...180).contains(maxLon),
              (-90...90).contains(minLat), (-90...90).contains(maxLat),
              minLon < maxLon, minLat < maxLat
        else { return nil }
        self.init(minLon: minLon, minLat: minLat, maxLon: maxLon, maxLat: maxLat)
    }
}
