// Copyright Bryan Carroll. Made with Love in New York. All rights reserved. 2026.

//
//  FormatterCache.swift
//  KWh Gas Companion
//
//  Creating a NumberFormatter or DateFormatter is expensive (it loads ICU locale
//  data); configuring an existing one and formatting with it is cheap. Views that
//  build a fresh formatter inside `body`, a list row or a chart axis label pay that
//  cost on every redraw. These helpers build each distinct configuration once and
//  reuse it.
//
//  Formatters are created once per key and never mutated afterwards, so sharing
//  them across threads is safe (Foundation formatters are thread-safe for
//  formatting since iOS 7). The cache itself is guarded by a lock.
//

import Foundation

enum FormatterCache {
    private static let lock = NSLock()
    private static var numberFormatters: [String: NumberFormatter] = [:]
    private static var dateFormatters: [String: DateFormatter] = [:]

    // MARK: Numbers

    /// Currency formatter. `code` nil = the user's locale currency.
    static func currency(code: String? = nil, fractionDigits: Int? = nil, locale: Locale = .current) -> NumberFormatter {
        let key = "cur|\(code ?? "-")|\(fractionDigits.map(String.init) ?? "-")|\(locale.identifier)"
        return number(key) {
            let f = NumberFormatter()
            f.locale = locale
            f.numberStyle = .currency
            if let code { f.currencyCode = code }
            if let fractionDigits {
                f.minimumFractionDigits = fractionDigits
                f.maximumFractionDigits = fractionDigits
            }
            return f
        }
    }

    /// Decimal formatter with a fixed digit range.
    static func decimal(minFraction: Int = 0, maxFraction: Int, grouping: Bool = true, locale: Locale = .current) -> NumberFormatter {
        let key = "dec|\(minFraction)|\(maxFraction)|\(grouping)|\(locale.identifier)"
        return number(key) {
            let f = NumberFormatter()
            f.locale = locale
            f.numberStyle = .decimal
            f.usesGroupingSeparator = grouping
            f.minimumFractionDigits = minFraction
            f.maximumFractionDigits = maxFraction
            return f
        }
    }

    // MARK: Dates

    /// Date formatter for a date/time style pair, in the user's locale and time zone.
    static func date(_ dateStyle: DateFormatter.Style, time timeStyle: DateFormatter.Style = .none) -> DateFormatter {
        let key = "style|\(dateStyle.rawValue)|\(timeStyle.rawValue)"
        return date(key) {
            let f = DateFormatter()
            f.dateStyle = dateStyle
            f.timeStyle = timeStyle
            return f
        }
    }

    /// Date formatter for a fixed pattern such as "MMM yyyy".
    /// `posix` uses en_US_POSIX (for machine-readable output); otherwise the user's locale.
    static func date(format: String, posix: Bool = false) -> DateFormatter {
        let key = "fmt|\(format)|\(posix)"
        return date(key) {
            let f = DateFormatter()
            if posix { f.locale = Locale(identifier: "en_US_POSIX") }
            f.dateFormat = format
            return f
        }
    }

    // MARK: Convenience

    static func string(_ value: Double, using formatter: NumberFormatter, fallback: String) -> String {
        formatter.string(from: NSNumber(value: value)) ?? fallback
    }

    // MARK: Storage

    private static func number(_ key: String, make: () -> NumberFormatter) -> NumberFormatter {
        lock.lock(); defer { lock.unlock() }
        if let cached = numberFormatters[key] { return cached }
        let made = make()
        numberFormatters[key] = made
        return made
    }

    private static func date(_ key: String, make: () -> DateFormatter) -> DateFormatter {
        lock.lock(); defer { lock.unlock() }
        if let cached = dateFormatters[key] { return cached }
        let made = make()
        dateFormatters[key] = made
        return made
    }
}
