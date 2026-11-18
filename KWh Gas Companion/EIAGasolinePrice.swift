//
//  EIAGasolinePrice.swift
//  KWh Gas Companion
//
//  Weekly U.S. retail regular gasoline price from the EIA "Gasoline and Diesel Fuel Update" page.
//  EIA publishes a price for nine states; every other state falls back to its PADD region average.
//  Same best-effort page read as `EIAResidentialElectricityPrice`, so no API key is needed.
//

import Foundation

struct EIAGasolineQuote: Equatable {
    let usdPerGallon: Double
    /// "California" for a state price, "Rocky Mountain (PADD 4)" for a regional one.
    let label: String
    let isStateLevel: Bool
    /// Week the price is for, as printed by EIA (e.g. "11/16/26").
    let asOf: String
}

enum EIAGasolinePrice {
    static let pageURL = URL(string: "https://www.eia.gov/petroleum/gasdiesel/")!

    /// States EIA publishes its own weekly gasoline price for.
    private static let stateRows: [String: String] = [
        "CA": "California", "CO": "Colorado", "FL": "Florida", "MA": "Massachusetts", "MN": "Minnesota",
        "NY": "New York", "OH": "Ohio", "TX": "Texas", "WA": "Washington"
    ]

    private struct Region { let code: String; let name: String; let states: [String] }

    // Petroleum Administration for Defense Districts (EIA's standard regions).
    private static let regions: [Region] = [
        Region(code: "PADD1A", name: "New England", states: ["CT", "ME", "MA", "NH", "RI", "VT"]),
        Region(code: "PADD1B", name: "Central Atlantic", states: ["DE", "DC", "MD", "NJ", "NY", "PA"]),
        Region(code: "PADD1C", name: "Lower Atlantic", states: ["FL", "GA", "NC", "SC", "VA", "WV"]),
        Region(code: "PADD2", name: "Midwest", states: ["IL", "IN", "IA", "KS", "KY", "MI", "MN", "MO", "NE", "ND", "OH", "OK", "SD", "TN", "WI"]),
        Region(code: "PADD3", name: "Gulf Coast", states: ["AL", "AR", "LA", "MS", "NM", "TX"]),
        Region(code: "PADD4", name: "Rocky Mountain", states: ["CO", "ID", "MT", "UT", "WY"]),
        Region(code: "PADD5", name: "West Coast", states: ["AK", "AZ", "CA", "HI", "NV", "OR", "WA"])
    ]

    static func fetch(stateAbbrev: String) async throws -> EIAGasolineQuote {
        let html = try await SPIHTTP.fetchHTML(url: pageURL)
        guard let quote = parse(html: html, stateAbbrev: stateAbbrev) else {
            throw NSError(domain: "EIA", code: -2, userInfo: [
                NSLocalizedDescriptionKey: "EIA gasoline price not found on the page."
            ])
        }
        return quote
    }

    /// Pure parser, so it can be tested against saved page text.
    static func parse(html: String, stateAbbrev: String) -> EIAGasolineQuote? {
        let text = plainText(from: html)

        // The gasoline table is the first one with a "date date date" header; the diesel table repeats
        // the same row names (U.S., California, PADDs) further down with different numbers.
        let dates = #"(\d{2}/\d{2}/\d{2}) (\d{2}/\d{2}/\d{2}) (\d{2}/\d{2}/\d{2})"#
        guard let headerRange = text.range(of: dates, options: .regularExpression) else { return nil }
        var section = String(text[headerRange.lowerBound...])
        if let diesel = section.range(of: "On-Highway Diesel") {
            section = String(section[..<diesel.lowerBound])
        }
        let asOf = firstGroups(in: String(text[headerRange]), pattern: dates)?.last ?? ""

        let st = stateAbbrev.uppercased()
        let num = #"(-?\d+\.\d+) (-?\d+\.\d+) (-?\d+\.\d+)"#

        // 1. State row. `(?<!less )` skips the "West Coast less California" regional row.
        if let name = stateRows[st],
           let price = latestPrice(in: section, pattern: #"(?<!less )\b"# + NSRegularExpression.escapedPattern(for: name) + " " + num) {
            return EIAGasolineQuote(usdPerGallon: price, label: name, isStateLevel: true, asOf: asOf)
        }

        // 2. The state's PADD region.
        if let region = regions.first(where: { $0.states.contains(st) }),
           let price = latestPrice(in: section, pattern: NSRegularExpression.escapedPattern(for: "(\(region.code))") + " " + num) {
            let number = region.code.dropFirst(4)
            return EIAGasolineQuote(usdPerGallon: price, label: "\(region.name) (PADD \(number))", isStateLevel: false, asOf: asOf)
        }

        // 3. National average.
        if let price = latestPrice(in: section, pattern: #"\bU\.S\. "# + num) {
            return EIAGasolineQuote(usdPerGallon: price, label: "U.S. average", isStateLevel: false, asOf: asOf)
        }
        return nil
    }

    /// The table lists the three most recent weeks oldest to newest, so the third number is the current price.
    private static func latestPrice(in text: String, pattern: String) -> Double? {
        guard let groups = firstGroups(in: text, pattern: pattern), groups.count >= 3,
              let value = Double(groups[2]), (1.0...10.0).contains(value) else { return nil }
        return value
    }

    private static func firstGroups(in text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).compactMap { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }

    private static func plainText(from html: String) -> String {
        var text = html
        for pattern in [#"(?is)<script.*?</script>"#, #"(?is)<style.*?</style>"#, #"<[^>]+>"#] {
            text = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        text = text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
        return text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }
}
