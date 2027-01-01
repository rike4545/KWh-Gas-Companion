//
//  StateElectricity.swift
//  KWh Gas Companion
//
//  Average home electricity price by state, and what it costs to charge at it.
//
//  The prices are public U.S. Energy Information Administration figures, as listed by
//  Home Cost Pulse for the month below. To update: copy the new month from
//  https://homecostpulse.com/ev-charging-cost-by-state/ and change `month`.
//

import Foundation

struct StateElectricityPrice: Identifiable, Hashable, Sendable {
    let code: String
    let name: String
    /// Average price a home pays, delivery and supply together.
    let centsPerKWh: Double

    var id: String { code }
    var dollarsPerKWh: Double { centsPerKWh / 100 }
    var page: URL {
        URL(string: "https://homecostpulse.com/electricity-rates/\(name.lowercased().replacingOccurrences(of: " ", with: "-"))/")
            ?? StateElectricity.site
    }
}

enum StateElectricity {
    static let month = "October 2026"
    static let usAverageCents = 18.64
    static let site = URL(string: "https://homecostpulse.com/")!
    static let source = URL(string: "https://www.eia.gov/electricity/monthly/")!
    /// Share of the power from the wall that reaches the battery.
    static let chargingEfficiency = 0.9

    static func price(_ code: String) -> StateElectricityPrice? { all.first { $0.code == code.uppercased() } }

    /// Dollars to drive `miles`, charging at home and counting charging losses.
    static func cost(miles: Double, milesPerKWh: Double, dollarsPerKWh: Double) -> Double? {
        guard miles >= 0, milesPerKWh > 0, dollarsPerKWh >= 0 else { return nil }
        return miles / milesPerKWh / chargingEfficiency * dollarsPerKWh
    }

    static let all: [StateElectricityPrice] = [
        .init(code: "AL", name: "Alabama", centsPerKWh: 16.80),
        .init(code: "AK", name: "Alaska", centsPerKWh: 28.54),
        .init(code: "AZ", name: "Arizona", centsPerKWh: 15.46),
        .init(code: "AR", name: "Arkansas", centsPerKWh: 13.84),
        .init(code: "CA", name: "California", centsPerKWh: 32.78),
        .init(code: "CO", name: "Colorado", centsPerKWh: 17.04),
        .init(code: "CT", name: "Connecticut", centsPerKWh: 25.26),
        .init(code: "DE", name: "Delaware", centsPerKWh: 19.90),
        .init(code: "DC", name: "District of Columbia", centsPerKWh: 26.66),
        .init(code: "FL", name: "Florida", centsPerKWh: 15.38),
        .init(code: "GA", name: "Georgia", centsPerKWh: 15.11),
        .init(code: "HI", name: "Hawaii", centsPerKWh: 49.68),
        .init(code: "ID", name: "Idaho", centsPerKWh: 13.25),
        .init(code: "IL", name: "Illinois", centsPerKWh: 19.95),
        .init(code: "IN", name: "Indiana", centsPerKWh: 18.14),
        .init(code: "IA", name: "Iowa", centsPerKWh: 14.45),
        .init(code: "KS", name: "Kansas", centsPerKWh: 15.45),
        .init(code: "KY", name: "Kentucky", centsPerKWh: 14.17),
        .init(code: "LA", name: "Louisiana", centsPerKWh: 13.50),
        .init(code: "ME", name: "Maine", centsPerKWh: 30.44),
        .init(code: "MD", name: "Maryland", centsPerKWh: 22.20),
        .init(code: "MA", name: "Massachusetts", centsPerKWh: 30.94),
        .init(code: "MI", name: "Michigan", centsPerKWh: 22.84),
        .init(code: "MN", name: "Minnesota", centsPerKWh: 15.80),
        .init(code: "MS", name: "Mississippi", centsPerKWh: 15.34),
        .init(code: "MO", name: "Missouri", centsPerKWh: 13.46),
        .init(code: "MT", name: "Montana", centsPerKWh: 15.12),
        .init(code: "NE", name: "Nebraska", centsPerKWh: 13.73),
        .init(code: "NV", name: "Nevada", centsPerKWh: 13.77),
        .init(code: "NH", name: "New Hampshire", centsPerKWh: 29.24),
        .init(code: "NJ", name: "New Jersey", centsPerKWh: 23.36),
        .init(code: "NM", name: "New Mexico", centsPerKWh: 16.15),
        .init(code: "NY", name: "New York", centsPerKWh: 28.59),
        .init(code: "NC", name: "North Carolina", centsPerKWh: 16.77),
        .init(code: "ND", name: "North Dakota", centsPerKWh: 13.42),
        .init(code: "OH", name: "Ohio", centsPerKWh: 19.77),
        .init(code: "OK", name: "Oklahoma", centsPerKWh: 14.66),
        .init(code: "OR", name: "Oregon", centsPerKWh: 16.37),
        .init(code: "PA", name: "Pennsylvania", centsPerKWh: 22.14),
        .init(code: "RI", name: "Rhode Island", centsPerKWh: 34.22),
        .init(code: "SC", name: "South Carolina", centsPerKWh: 16.95),
        .init(code: "SD", name: "South Dakota", centsPerKWh: 15.75),
        .init(code: "TN", name: "Tennessee", centsPerKWh: 13.21),
        .init(code: "TX", name: "Texas", centsPerKWh: 16.17),
        .init(code: "UT", name: "Utah", centsPerKWh: 12.78),
        .init(code: "VT", name: "Vermont", centsPerKWh: 25.77),
        .init(code: "VA", name: "Virginia", centsPerKWh: 17.89),
        .init(code: "WA", name: "Washington", centsPerKWh: 15.04),
        .init(code: "WV", name: "West Virginia", centsPerKWh: 16.76),
        .init(code: "WI", name: "Wisconsin", centsPerKWh: 18.94),
        .init(code: "WY", name: "Wyoming", centsPerKWh: 15.75)
    ]
}
