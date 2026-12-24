import Foundation
import OctetSDK

// The Generate screen's region: a type from the dropdown plus its parameters.
// Validation, the display label and the `OctetRegion` it builds all live here,
// so Generate stays disabled until `problem` is nil and a region factory is
// never called with input it would reject. LOCKSTEP with Android RegionChoice.kt:
// same types, labels, defaults and messages.

/// The region types the Generate screen can prove, in dropdown order.
enum RegionKind: String, Codable, CaseIterable, Identifiable {
    case country, subdivision, city, circle, ellipse, box, cells, earth, voxels

    var id: String { rawValue }

    var title: String {
        switch self {
        case .country: return "Country"
        case .subdivision: return "Subdivision"
        case .city: return "City"
        case .circle: return "Circle"
        case .ellipse: return "Ellipse"
        case .box: return "Box (3D)"
        case .cells: return "Cell set (S2)"
        case .earth: return "Earth"
        case .voxels: return "Voxel set"
        }
    }

    /// Finer than a subdivision: the types "Answer area questions at PLAUSIBLE" can help.
    var belowSubdivision: Bool { self != .country && self != .subdivision && self != .earth }

    /// Types this app offers: those every SDK build has, plus any the channel adds.
    static var offered: [RegionKind] {
        allCases.filter { baseKinds.contains($0) || Channel.extraRegionKinds.contains($0) }
    }

    private static let baseKinds: Set<RegionKind> = [.country, .subdivision, .city, .circle, .ellipse, .box, .earth]
}

/// Circle radius choices, in metres.
let circleRadiiM = [25, 50, 100, 500, 5_000]

/// Height range of one voxel-set entry, in bins of `2^(25 − zoom)` m.
struct HeightBins: Equatable {
    let zoom: Int
    let fMin: Int64
    let fMax: Int64
}

/// The selected region type and its parameters. Persisted in `AppSettings`
/// WITHOUT the coordinate fields (centre, box bounds): those are refilled from
/// the current location, so the device's position is never written to disk.
struct RegionChoice: Codable, Equatable {
    var kind: RegionKind = .country
    /// The country the user picked; nil = follow the GPS country.
    var countryISO: String?
    var subdivision = "GB-ENG"
    var city = "London"
    var radiusM = 50
    var semiMajorM = "200"
    var semiMinorM = "100"
    var rotationDeg = "0"
    var altMinM = "-100"
    var altMaxM = "1000"
    var s2Token = S2Token.token(S2Token.parent(S2Token.sampleLeaf, level: 13))
    var earthMaxAltM = "10000"

    // Never persisted (see CodingKeys).
    var gpsCountryISO: String?
    var lat = ""
    var lon = ""
    var latMin = ""
    var latMax = ""
    var lonMin = ""
    var lonMax = ""

    enum CodingKeys: String, CodingKey {
        case kind, countryISO, subdivision, city, radiusM, semiMajorM, semiMinorM, rotationDeg
        case altMinM, altMaxM, s2Token, earthMaxAltM
    }

    // MARK: - parsed parameters

    var effectiveCountryISO: String { countryISO ?? gpsCountryISO ?? defaultCountry.id }
    var subdivisionCode: String { subdivision.trimmingCharacters(in: .whitespaces).uppercased() }
    var cityName: String { city.trimmingCharacters(in: .whitespaces) }

    var centre: (lat: Double, lon: Double)? {
        guard let la = num(lat), let lo = num(lon), (-90...90).contains(la), (-180...180).contains(lo) else { return nil }
        return (la, lo)
    }

    var cellId: UInt64? { S2Token.parse(s2Token) }

    var heightBins: HeightBins? {
        guard let lo = num(altMinM), let hi = num(altMaxM) else { return nil }
        return S2Token.heightBins(altMinM: lo, altMaxM: hi)
    }

    // MARK: - validation

    /// Why Generate is disabled, or nil when the parameters make a valid region.
    var problem: String? {
        switch kind {
        case .country:
            return isCountryCode(effectiveCountryISO) ? nil : "Pick a country"
        case .subdivision:
            return isSubdivisionCode(subdivisionCode) ? nil : "Enter an ISO 3166-2 code such as GB-ENG or US-NY"
        case .city:
            return cityName.isEmpty ? "Enter a city name" : nil
        case .circle:
            if centre == nil { return centreProblem }
            return circleRadiiM.contains(radiusM) ? nil : "Pick a radius"
        case .ellipse:
            if centre == nil { return centreProblem }
            guard let major = num(semiMajorM), let minor = num(semiMinorM), minor > 0, major >= minor else {
                return "Semi-axes must be above 0 m, the first at least the second"
            }
            guard let rot = num(rotationDeg), rot >= 0, rot < 360 else { return "Rotation must be 0 to 359.9°" }
            return nil
        case .box:
            guard let a = num(latMin), let b = num(latMax), a < b, a >= -90, b <= 90,
                  let c = num(lonMin), let d = num(lonMax), c < d, c >= -180, d <= 180 else {
                return "Set the box: min below max, latitude −90 to 90, longitude −180 to 180"
            }
            guard let lo = num(altMinM), let hi = num(altMaxM), lo < hi else { return "Altitude min must be below max" }
            return nil
        case .cells:
            return cellId == nil ? cellProblem : nil
        case .earth:
            guard let m = num(earthMaxAltM), m > 0 else { return "Max altitude must be above 0 m" }
            return nil
        case .voxels:
            if cellId == nil { return cellProblem }
            return heightBins == nil ? "Altitude min must be below max, within ±100,000 m" : nil
        }
    }

    private var centreProblem: String { "Set a centre: latitude −90 to 90, longitude −180 to 180" }
    private var cellProblem: String { "Enter an S2 cell token (1 to 16 hex digits)" }

    // MARK: - the region

    /// The region to prove, or nil while `problem` is set (or the channel lacks the type).
    func makeRegion() -> OctetRegion? {
        guard problem == nil else { return nil }
        switch kind {
        case .country:
            return .country(isoCode: effectiveCountryISO)
        case .subdivision:
            return .subdivision(isoCode: subdivisionCode)
        case .city:
            return .city(name: cityName)
        case .circle:
            guard let c = centre else { return nil }
            return .disc(center: LatLon(c.lat, c.lon), radiusMeters: Double(radiusM))
        case .ellipse:
            guard let c = centre, let major = num(semiMajorM), let minor = num(semiMinorM),
                  let rot = num(rotationDeg) else { return nil }
            return .ellipse(center: LatLon(c.lat, c.lon), semiMajorM: major, semiMinorM: minor, headingDeg: rot)
        case .box:
            guard let a = num(latMin), let b = num(latMax), let c = num(lonMin), let d = num(lonMax),
                  let lo = num(altMinM), let hi = num(altMaxM) else { return nil }
            return .box3D(latRange: a...b, lonRange: c...d, altRange: lo...hi)
        case .earth:
            guard let m = num(earthMaxAltM) else { return nil }
            return .earth(maxAltitudeMeters: m)
        case .cells:
            guard let id = cellId else { return nil }
            return Channel.s2Region(cellId: id, heights: nil)
        case .voxels:
            guard let id = cellId, let h = heightBins else { return nil }
            return Channel.s2Region(cellId: id, heights: h)
        }
    }

    // MARK: - labels (non-sensitive: coordinates rounded to 2 decimals, about 1 km)

    /// Result-card and stored-proof label, e.g. "Within 50 m of 51.50, −0.12".
    var label: String {
        switch kind {
        case .country: return "In \(countryName(for: effectiveCountryISO))"
        case .subdivision: return "In \(subdivisionCode)"
        case .city: return "In \(cityName)"
        case .circle: return "Within \(distance(Double(radiusM))) of \(centreText)"
        case .ellipse:
            return "In \(metres(semiMajorM)) × \(metres(semiMinorM)) m ellipse at \(centreText), rotated \(metres(rotationDeg))°"
        case .box:
            return "In box \(coord(latMin))…\(coord(latMax)), \(coord(lonMin))…\(coord(lonMax)), \(altText) m"
        case .cells: return "In S2 cell \(cellText)"
        case .earth: return "On Earth, up to \(metres(earthMaxAltM)) m"
        case .voxels: return "In S2 voxel \(cellText), \(altText) m"
        }
    }

    /// Stored with the proof: the type's parameters, coordinates rounded like `label`.
    var params: String {
        switch kind {
        case .country: return "iso=\(effectiveCountryISO)"
        case .subdivision: return "iso=\(subdivisionCode)"
        case .city: return "name=\(cityName)"
        case .circle: return "centre=\(plainCentre);radius_m=\(radiusM)"
        case .ellipse:
            return "centre=\(plainCentre);semi_major_m=\(metres(semiMajorM));semi_minor_m=\(metres(semiMinorM));rotation_deg=\(metres(rotationDeg))"
        case .box:
            return "lat=\(plain(latMin))..\(plain(latMax));lon=\(plain(lonMin))..\(plain(lonMax));alt_m=\(metres(altMinM))..\(metres(altMaxM))"
        case .cells: return "token=\(s2Token.lowercased());level=\(cellId.map(S2Token.level) ?? 0)"
        case .earth: return "max_alt_m=\(metres(earthMaxAltM))"
        case .voxels:
            return "token=\(s2Token.lowercased());level=\(cellId.map(S2Token.level) ?? 0);alt_m=\(metres(altMinM))..\(metres(altMaxM))"
        }
    }

    /// For the sanitized debug feed: never a coordinate.
    var logTag: String {
        switch kind {
        case .country: return effectiveCountryISO
        case .subdivision: return subdivisionCode
        default: return kind.rawValue
        }
    }

    private var centreText: String { "\(coord(lat)), \(coord(lon))" }
    private var plainCentre: String { "\(plain(lat)),\(plain(lon))" }
    private var altText: String { "\(metres(altMinM))…\(metres(altMaxM))" }
    private var cellText: String {
        guard let id = cellId else { return s2Token }
        return "\(S2Token.token(id)) (level \(S2Token.level(id)))"
    }

    // MARK: - location

    /// Fill the centre and the box (±0.005° around the fix) from a location.
    mutating func useLocation(lat la: Double, lon lo: Double) {
        lat = String(format: "%.5f", la)
        lon = String(format: "%.5f", lo)
        latMin = String(format: "%.5f", max(-90, la - 0.005))
        latMax = String(format: "%.5f", min(90, la + 0.005))
        lonMin = String(format: "%.5f", max(-180, lo - 0.005))
        lonMax = String(format: "%.5f", min(180, lo + 0.005))
    }

    /// First fix: default the centre to the current location unless one is set.
    mutating func fillLocationIfEmpty(lat la: Double, lon lo: Double) {
        if [lat, lon, latMin, latMax, lonMin, lonMax].allSatisfy(\.isEmpty) { useLocation(lat: la, lon: lo) }
    }
}

// MARK: - parsing + formatting helpers

/// A finite number from a text field ("−" accepted for minus), else nil.
private func num(_ s: String) -> Double? {
    let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "−", with: "-")
    guard let v = Double(t), v.isFinite else { return nil }
    return v
}

private func isCountryCode(_ s: String) -> Bool {
    s.count == 2 && s.allSatisfy { $0.isASCII && $0.isUppercase }
}

/// ISO 3166-2 shape the SDK accepts: two letters, a hyphen, 1–3 letters or digits.
func isSubdivisionCode(_ s: String) -> Bool {
    let c = Array(s)
    guard (4...6).contains(c.count), c[2] == "-" else { return false }
    return c[0...1].allSatisfy { $0.isASCII && $0.isUppercase }
        && c[3...].allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
}

/// Coordinate for a label: 2 decimals, typographic minus.
private func coord(_ s: String) -> String {
    guard let v = num(s) else { return "?" }
    return String(format: "%.2f", v).replacingOccurrences(of: "-", with: "−")
}

/// Coordinate for stored params: 2 decimals, ASCII minus.
private func plain(_ s: String) -> String {
    guard let v = num(s) else { return "?" }
    return String(format: "%.2f", v)
}

/// A metre value for a label: whole numbers plain, else one decimal.
private func metres(_ s: String) -> String {
    guard let v = num(s) else { return "?" }
    let text = v == v.rounded() && abs(v) < 1e15 ? String(Int64(v)) : String(format: "%.1f", v)
    return text.replacingOccurrences(of: "-", with: "−")
}

private func distance(_ m: Double) -> String {
    m >= 1_000 ? "\(metres(String(m / 1_000))) km" : "\(metres(String(m))) m"
}

// MARK: - S2 tokens (sample-side: the SDK has no public lat/lon → cell helper)

enum S2Token {
    /// The level-30 cell at London (51.5074, −0.1278), from the SDK's S2 test vectors.
    /// Its ancestors are the sample cells the level menu offers.
    static let sampleLeaf: UInt64 = 0x4876_04ce_3674_8fa9
    static let sampleLevels = Array(10...16)

    /// A cell id from its token (1–16 hex digits, trailing zeros dropped), or nil when
    /// it is not a valid S2 cell: face 0–5 and the lowest set bit at an even position.
    static func parse(_ token: String) -> UInt64? {
        let t = token.trimmingCharacters(in: .whitespaces).lowercased()
        guard (1...16).contains(t.count), t.allSatisfy(\.isHexDigit) else { return nil }
        guard let id = UInt64(t.padding(toLength: 16, withPad: "0", startingAt: 0), radix: 16) else { return nil }
        let lsb = id & (0 &- id)
        return (id >> 61) < 6 && lsb & 0x1555_5555_5555_5555 != 0 ? id : nil
    }

    static func token(_ id: UInt64) -> String {
        var s = String(id, radix: 16)
        s = String(repeating: "0", count: 16 - s.count) + s
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }

    static func level(_ id: UInt64) -> Int { 30 - id.trailingZeroBitCount / 2 }

    /// The ancestor of `id` at `level` (not deeper than `id`'s own level).
    static func parent(_ id: UInt64, level: Int) -> UInt64 {
        let l: UInt64 = 1 << UInt64(2 * (30 - level))
        return (id & (0 &- l)) | l
    }

    /// `[altMin, altMax)` m as one voxel-set height range: 1 m bins (zoom 25), then
    /// merged to the coarsest zoom that still states it exactly, as the SDK requires.
    static func heightBins(altMinM: Double, altMaxM: Double) -> HeightBins? {
        guard altMinM < altMaxM, abs(altMinM) <= 100_000, abs(altMaxM) <= 100_000 else { return nil }
        var zoom = 25
        var lo = Int64(altMinM.rounded(.down))
        var hi = Int64(altMaxM.rounded(.up)) - 1
        while zoom > 0 && lo & 1 == 0 && hi & 1 == 1 {
            lo >>= 1
            hi = (hi - 1) >> 1
            zoom -= 1
        }
        return HeightBins(zoom: zoom, fMin: lo, fMax: hi)
    }
}
