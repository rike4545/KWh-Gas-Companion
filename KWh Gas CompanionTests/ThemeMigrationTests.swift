import Foundation
import Testing
@testable import KWh_Gas_Companion

struct ThemeMigrationTests {

    private func freshDefaults() -> UserDefaults {
        let suite = "ThemeMigrationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func movesStoredNonTeslaThemeToTesla() {
        let defaults = freshDefaults()
        defaults.set("sprout", forKey: "themePreset")
        defaults.set("rivian", forKey: "uiStyle")

        ThemeMigration.runIfNeeded(defaults: defaults)

        #expect(defaults.string(forKey: "themePreset") == "tesla")
        #expect(defaults.object(forKey: "uiStyle") == nil)
    }

    @Test func leavesFreshInstallAlone() {
        let defaults = freshDefaults()

        ThemeMigration.runIfNeeded(defaults: defaults)

        #expect(defaults.string(forKey: "themePreset") == nil)
        #expect(defaults.bool(forKey: ThemeMigration.doneKey))
    }

    @Test func runsOnlyOnce() {
        let defaults = freshDefaults()
        defaults.set("classic", forKey: "themePreset")
        ThemeMigration.runIfNeeded(defaults: defaults)

        // User deliberately re-picks another theme afterwards.
        defaults.set("sprout", forKey: "themePreset")
        ThemeMigration.runIfNeeded(defaults: defaults)

        #expect(defaults.string(forKey: "themePreset") == "sprout")
    }
}
