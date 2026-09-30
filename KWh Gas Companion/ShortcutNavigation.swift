import Observation

/// Retains a shortcut destination until the root view is ready, including cold launches.
@MainActor
@Observable
final class ShortcutNavigation {
    static let shared = ShortcutNavigation()
    var requestedTab: String?

    func request(_ tab: String) {
        requestedTab = tab
    }
}
