//
//  SuperchargerSiteLayout.swift
//  KWh Gas Companion
//
//  Structured, source-aware model for Supercharger site schematics.
//  Physical geometry is never presented as verified unless an upstream source
//  explicitly provides that confidence.
//

import Foundation

public enum SCSiteDataConfidence: String, Codable, Hashable, Sendable, CaseIterable {
    case verified
    case community
    case estimated
    case unknown

    public var displayName: String {
        switch self {
        case .verified: return "Verified"
        case .community: return "Community"
        case .estimated: return "Estimated"
        case .unknown: return "Unknown"
        }
    }
}

public enum SCChargerGeneration: String, Codable, Hashable, Sendable {
    case v2
    case v3
    case v4
    case unknown

    public var displayName: String {
        switch self {
        case .v2: return "V2"
        case .v3: return "V3"
        case .v4: return "V4"
        case .unknown: return "Unknown"
        }
    }
}

public enum SCStallStatus: String, Codable, Hashable, Sendable {
    case available
    case occupied
    case unavailable
    case unknown
}

public enum SCStallParkingStyle: String, Codable, Hashable, Sendable {
    case backIn
    case pullIn
    case pullThrough
    case curbside
    case unknown

    public var displayName: String {
        switch self {
        case .backIn: return "Back-in"
        case .pullIn: return "Pull-in"
        case .pullThrough: return "Pull-through"
        case .curbside: return "Curbside"
        case .unknown: return "Unknown"
        }
    }
}

public enum SCAccessibilityType: String, Codable, Hashable, Sendable {
    case standard
    case accessible
    case vanAccessible
    case unknown
}

public struct SCSitePoint: Codable, Hashable, Sendable {
    /// Normalized horizontal position in the site drawing (0...1).
    public var x: Double
    /// Normalized vertical position in the site drawing (0...1).
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
    }
}

public struct SCChargingStall: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var label: String
    public var position: SCSitePoint
    public var headingDegrees: Double
    public var generation: SCChargerGeneration
    public var maximumPowerKW: Int?
    public var parkingStyle: SCStallParkingStyle
    public var accessibility: SCAccessibilityType
    public var cabinetID: String?
    public var status: SCStallStatus
    public var confidence: SCSiteDataConfidence

    public init(
        id: String,
        label: String,
        position: SCSitePoint,
        headingDegrees: Double = 0,
        generation: SCChargerGeneration = .unknown,
        maximumPowerKW: Int? = nil,
        parkingStyle: SCStallParkingStyle = .unknown,
        accessibility: SCAccessibilityType = .unknown,
        cabinetID: String? = nil,
        status: SCStallStatus = .unknown,
        confidence: SCSiteDataConfidence = .unknown
    ) {
        self.id = id
        self.label = label
        self.position = position
        self.headingDegrees = headingDegrees
        self.generation = generation
        self.maximumPowerKW = maximumPowerKW
        self.parkingStyle = parkingStyle
        self.accessibility = accessibility
        self.cabinetID = cabinetID
        self.status = status
        self.confidence = confidence
    }
}

public struct SCPowerCabinet: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var label: String
    public var position: SCSitePoint
    public var maximumPowerKW: Int?
    public var connectedStallIDs: [String]
    public var confidence: SCSiteDataConfidence

    public init(
        id: String,
        label: String,
        position: SCSitePoint,
        maximumPowerKW: Int? = nil,
        connectedStallIDs: [String],
        confidence: SCSiteDataConfidence = .unknown
    ) {
        self.id = id
        self.label = label
        self.position = position
        self.maximumPowerKW = maximumPowerKW
        self.connectedStallIDs = connectedStallIDs
        self.confidence = confidence
    }
}

public struct SCSiteEntrance: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var label: String
    public var position: SCSitePoint
    public var headingDegrees: Double
    public var confidence: SCSiteDataConfidence

    public init(
        id: String,
        label: String,
        position: SCSitePoint,
        headingDegrees: Double,
        confidence: SCSiteDataConfidence
    ) {
        self.id = id
        self.label = label
        self.position = position
        self.headingDegrees = headingDegrees
        self.confidence = confidence
    }
}

public struct SuperchargerSiteLayout: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var stalls: [SCChargingStall]
    public var cabinets: [SCPowerCabinet]
    public var entrances: [SCSiteEntrance]
    public var confidence: SCSiteDataConfidence
    public var lastVerified: Date?
    public var note: String?

    public init(
        id: String,
        stalls: [SCChargingStall],
        cabinets: [SCPowerCabinet],
        entrances: [SCSiteEntrance],
        confidence: SCSiteDataConfidence,
        lastVerified: Date? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.stalls = stalls
        self.cabinets = cabinets
        self.entrances = entrances
        self.confidence = confidence
        self.lastVerified = lastVerified
        self.note = note
    }

    public var availableStalls: [SCChargingStall] {
        stalls.filter { $0.status == .available }
    }

    public func cabinet(for stall: SCChargingStall) -> SCPowerCabinet? {
        guard let cabinetID = stall.cabinetID else { return nil }
        return cabinets.first { $0.id == cabinetID }
    }

    /// Returns a useful stall only when availability is actually known.
    /// Unknown per-stall availability deliberately produces no recommendation.
    public var recommendedAvailableStall: SCChargingStall? {
        guard !availableStalls.isEmpty else { return nil }
        let entrance = entrances.first?.position ?? SCSitePoint(x: 0.5, y: 0.95)
        return availableStalls.min { lhs, rhs in
            Self.distanceSquared(lhs.position, entrance) < Self.distanceSquared(rhs.position, entrance)
        }
    }

    private static func distanceSquared(_ lhs: SCSitePoint, _ rhs: SCSitePoint) -> Double {
        let dx = lhs.x - rhs.x
        let dy = lhs.y - rhs.y
        return dx * dx + dy * dy
    }
}

// MARK: - Safe schematic fallback

public extension SuperchargerSiteLayout {
    /// Generates a deterministic schematic when an exact surveyed site layout is unavailable.
    ///
    /// The generated geometry is intentionally marked estimated. Known station metadata
    /// (stall count and site maximum power) may be used, but the physical placement of
    /// stalls/cabinets is not claimed to match the real parking lot.
    static func schematic(
        for site: TeslaNearbySite,
        detail: TeslaSuperchargerDetail?
    ) -> SuperchargerSiteLayout {
        let rawCount = detail?.stallCount ?? 12
        let stallCount = min(max(rawCount, 1), 80)
        let maxKW = detail?.maxKw
        let generation = generationEstimate(maxKW: maxKW)

        let preferredPerRow: Int = {
            if stallCount <= 8 { return stallCount }
            if stallCount <= 16 { return 8 }
            if stallCount <= 32 { return 10 }
            return 12
        }()
        let rowCount = Int(ceil(Double(stallCount) / Double(max(preferredPerRow, 1))))

        var stalls: [SCChargingStall] = []
        stalls.reserveCapacity(stallCount)

        for index in 0..<stallCount {
            let row = index / preferredPerRow
            let column = index % preferredPerRow
            let rowStart = row * preferredPerRow
            let countInRow = min(preferredPerRow, stallCount - rowStart)

            let x: Double
            if countInRow <= 1 {
                x = 0.50
            } else {
                x = 0.10 + (Double(column) / Double(countInRow - 1)) * 0.80
            }

            let y: Double
            if rowCount <= 1 {
                y = 0.46
            } else {
                y = 0.24 + (Double(row) / Double(rowCount - 1)) * 0.48
            }

            let bay = (index / 2) + 1
            let suffix = index.isMultiple(of: 2) ? "A" : "B"
            let stallID = "stall-\(index + 1)"
            let cabinetNumber = (index / 8) + 1

            stalls.append(
                SCChargingStall(
                    id: stallID,
                    label: "\(bay)\(suffix)",
                    position: SCSitePoint(x: x, y: y),
                    headingDegrees: row.isMultiple(of: 2) ? 0 : 180,
                    generation: generation,
                    maximumPowerKW: maxKW,
                    parkingStyle: .unknown,
                    accessibility: .unknown,
                    cabinetID: "cabinet-\(cabinetNumber)",
                    status: .unknown,
                    confidence: .estimated
                )
            )
        }

        let groups = Dictionary(grouping: stalls) { $0.cabinetID ?? "cabinet-1" }
        let sortedGroupIDs = groups.keys.sorted {
            Self.numericSuffix($0) < Self.numericSuffix($1)
        }

        let cabinets: [SCPowerCabinet] = sortedGroupIDs.enumerated().map { offset, id in
            let connected = groups[id] ?? []
            let meanX = connected.isEmpty
                ? 0.5
                : connected.map(\.position.x).reduce(0, +) / Double(connected.count)

            let y = offset.isMultiple(of: 2) ? 0.10 : 0.86
            return SCPowerCabinet(
                id: id,
                label: "Cabinet \(offset + 1)",
                position: SCSitePoint(x: meanX, y: y),
                maximumPowerKW: nil,
                connectedStallIDs: connected.map(\.id),
                confidence: .estimated
            )
        }

        return SuperchargerSiteLayout(
            id: "layout-\(site.id)",
            stalls: stalls,
            cabinets: cabinets,
            entrances: [
                SCSiteEntrance(
                    id: "main-entrance",
                    label: "Main entrance",
                    position: SCSitePoint(x: 0.5, y: 0.98),
                    headingDegrees: 0,
                    confidence: .estimated
                )
            ],
            confidence: .estimated,
            lastVerified: nil,
            note: "Schematic generated from available station metadata. Stall and cabinet positions are illustrative until a verified site plan is available."
        )
    }

    private static func generationEstimate(maxKW: Int?) -> SCChargerGeneration {
        guard let maxKW, maxKW > 0 else { return .unknown }
        if maxKW <= 150 { return .v2 }
        if maxKW <= 250 { return .v3 }
        return .v4
    }

    private static func numericSuffix(_ value: String) -> Int {
        Int(value.split(separator: "-").last ?? "") ?? 0
    }
}
