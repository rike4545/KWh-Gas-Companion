// Copyright Bryan Carroll. Made with Love in New York. All rights reserved. 2026.

//
//  MonthlyTotals.swift
//  KWh Gas Companion
//
//  Monthly spend totals for the trend charts. Kept out of the view builders and
//  fully typed: the inline Dictionary(grouping:) → map(tuple) → reduce(0) chains
//  this replaces each took ~2 s for the Swift type checker.
//

import Foundation

struct MonthlyTotal: Hashable {
    let month: Date
    let total: Double
}

extension Array where Element == ExpenseEntry {
    /// Total `amount` per calendar month (month start dates), oldest first.
    func monthlyTotals(calendar: Calendar = .current) -> [MonthlyTotal] {
        var totals: [Date: Double] = [:]
        for entry in self {
            let month: Date = calendar.dateInterval(of: .month, for: entry.date)?.start ?? entry.date
            totals[month, default: 0.0] += entry.amount
        }
        return totals
            .map { MonthlyTotal(month: $0.key, total: $0.value) }
            .sorted { $0.month < $1.month }
    }
}
