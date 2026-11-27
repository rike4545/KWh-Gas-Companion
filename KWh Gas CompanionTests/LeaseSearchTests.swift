import Foundation
import Testing
@testable import KWh_Gas_Companion

/// Tools search matches every typed word against a keyword blob per tool. A tool with no keyword entry
/// is only findable by its title and subtitle, so these pin the words people actually type for leases.
struct LeaseSearchTests {

    /// Same rule as the Tools screen: every word must start a blob word or appear inside the blob.
    private func matches(_ kind: CalculatorKind, _ query: String) -> Bool {
        let hay = kind._calcDashSearchBlob.lowercased()
        let words = hay.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let tokens = query.lowercased().split(separator: " ").map(String.init)
        return tokens.allSatisfy { token in
            words.contains(where: { $0.hasPrefix(token) }) || hay.contains(token)
        }
    }

    @Test func inspectorIsFoundByWhatPeopleType() {
        let queries = [
            "lease", "lease return", "return", "wear and tear", "excess wear", "end of lease",
            "turn in", "scratch", "dent", "bumper", "rocker", "wheel", "tread", "key fob", "inspection", "damage"
        ]
        for query in queries {
            #expect(matches(.leaseReturnInspector, query), "no match for \"\(query)\"")
        }
    }

    @Test func leaseMileageIsFoundByAllowanceWords() {
        for query in ["lease", "mileage", "overage", "allowance", "excess mileage", "end of lease"] {
            #expect(matches(.leaseMileage, query), "no match for \"\(query)\"")
        }
    }

    @Test func inspectorIsInTheSaveMoneyGroup() {
        #expect(CalculatorKind.leaseReturnInspector._calcDashCategory == CalculatorKind.leaseMileage._calcDashCategory)
    }
}
