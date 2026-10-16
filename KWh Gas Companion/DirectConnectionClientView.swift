//
//  DirectConnectionClientView.swift
//  KWh Gas Companion
//
//  TeslaMate home: live vehicle status in a Tesla-app layout, plus entry
//  points to drives, charging, battery, timeline, period summary, and
//  software updates. Works with TeslaMateApi, MyTeslaMate, or demo data.
//

import SwiftUI
import MapKit

@MainActor
struct DirectConnectionClientView: View {
    @ObservedObject private var store = TeslaMateStore.shared

    var body: some View {
        Group {
            if store.hasData {
                TeslaMateHomeView()
            } else {
                TeslaMateOnboardingView()
            }
        }
        .navigationTitle(store.hasData ? (store.selectedCar?.name ?? "TeslaMate") : "TeslaMate")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Onboarding

@MainActor
private struct TeslaMateOnboardingView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared

    var body: some View {
        TMScreen {
            VStack(spacing: 12) {
                SparkyMascot(mood: .happy, size: 96)
                    .padding(.top, 12)
                Text("Connect your TeslaMate")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(theme.tokens.textPrimary)
                Text("See live status, every drive and charge, battery health, vampire drain, and what you've saved over gas, straight from your self-hosted TeslaMate or MyTeslaMate.")
                    .font(.subheadline)
                    .foregroundStyle(theme.tokens.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)

            NavigationLink {
                TeslaMateConnectionView()
            } label: {
                Label("Connect a server", systemImage: "link")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)

            Button {
                store.demoMode = true
            } label: {
                Label("Explore with demo data", systemImage: "play.rectangle")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)

            NavigationLink {
                DirectConnectionSetupWizardView()
            } label: {
                TMNavCard(title: "New to TeslaMate?", subtitle: "Step-by-step setup for TeslaMate, TeslaMateApi, and remote access.", systemImage: "questionmark.circle")
            }
            .buttonStyle(.plain)

            TMSectionHeader(title: "What you get", systemImage: "sparkles")
            VStack(alignment: .leading, spacing: 12) {
                featureRow("bolt.car", "Live status", "Battery, range, charging power, climate, locks, tire pressure, and location.")
                featureRow("map", "Drive details", "Route map, speed, power, and elevation charts, plus a gas-savings estimate for each drive.")
                featureRow("chart.xyaxis.line", "Charging details", "Charge curve, AC or DC, efficiency, and cost per kWh.")
                featureRow("battery.100percent", "Battery health", "Capacity and degradation, with state-of-charge trends.")
                featureRow("moon.zzz", "Timeline & vampire drain", "Every drive, charge, and parked stretch, with the battery lost while parked.")
                featureRow("calendar", "Period summaries", "Distance, energy, cost, and savings for any time range.")
                featureRow("bell.badge", "Alerts & Live Activities", "Get notified when charging starts or finishes, a drive begins, or the battery runs low.")
                featureRow("lock.shield", "Private", "Credentials stay in the iOS Keychain and only go to your server. No third-party cloud.")
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.tokens.cardBG))
        }
    }

    private func featureRow(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.tokens.accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(theme.tokens.textPrimary)
                Text(detail).font(.caption).foregroundStyle(theme.tokens.textSecondary)
            }
        }
    }
}

// MARK: - Home

@MainActor
struct TeslaMateHomeView: View {
    @Environment(\.brandTheme) private var theme
    @ScaledMetric(relativeTo: .largeTitle) private var batteryFontSize: CGFloat = 52
    @ScaledMetric(relativeTo: .largeTitle) private var carIconSize: CGFloat = 58
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var importedSessionStore: TeslaFiSessionStore
    @ObservedObject private var store = TeslaMateStore.shared
    @AppStorage("teslamate.live_polling") private var livePolling = true
    @AppStorage("teslamate.live_interval") private var liveInterval: Double = 30
    @AppStorage("direct_connection.live_activities.enabled") private var liveActivitiesEnabled = false
    private let prefs = TMPrefs()

    @State private var toast: String?
    @State private var showDiagnostics = false
    @State private var confirmWake = false
    @State private var showTonight = false

    private var miles: Bool { store.prefersMiles }
    private var fahrenheit: Bool { store.prefersFahrenheit }

    var body: some View {
        TMScreen {
            banners
            if let status = store.status {
                heroCard(status)
                SparkyStatusCard(status: status) { showTonight = true }
                controlRow
                locationCard(status)
                vehicleTiles(status)
                tireCard(status)
            } else if store.isLoading {
                ProgressView("Loading vehicle…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else {
                controlRow
                TMMessageCard(title: "No live status yet", message: "Pull down to refresh. Live status needs TeslaMateApi's MQTT connection, but drives and charges still work without it.", systemImage: "antenna.radiowaves.left.and.right.slash")
            }
            weekSummary
            exploreSection
            toolsSection
            footer
        }
        .refreshable { await store.refresh() }
        .task { await store.refresh() }
        .task(id: livePolling && scenePhase == .active) {
            guard livePolling, scenePhase == .active, !store.demoMode else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(max(15, liveInterval)))
                if Task.isCancelled { break }
                await store.refresh(liveOnly: true)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if store.cars.count > 1 {
                    Menu {
                        Picker("Vehicle", selection: Binding(get: { store.selectedCarID ?? -1 }, set: { store.selectedCarID = $0 })) {
                            ForEach(store.cars) { Text($0.name).tag($0.id) }
                        }
                    } label: {
                        Image(systemName: "car.2")
                    }
                    .accessibilityLabel("Switch vehicle")
                }
                NavigationLink {
                    TeslaMateConnectionView()
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Connection and settings")
            }
        }
        .onChange(of: store.selectedCarID) { _, _ in
            Task { await store.refresh() }
        }
        .sheet(isPresented: $showDiagnostics) {
            NavigationStack { TeslaMateDiagnosticsView() }
        }
        .fullScreenCover(isPresented: $showTonight) {
            TeslaMateTonightView()
        }
        .confirmationDialog("Wake the car?", isPresented: $confirmWake, titleVisibility: .visible) {
            Button("Wake up") { run(.wakeUp) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Waking the car keeps it from sleeping and adds vampire drain. TeslaMateApi needs ENABLE_COMMANDS=true and COMMANDS_WAKE=true.")
        }
        .overlay(alignment: .bottom) { toastView }
    }

    // MARK: Banners

    @ViewBuilder
    private var banners: some View {
        if store.demoMode {
            HStack {
                Label("Demo data", systemImage: "play.rectangle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.tokens.accent)
                Spacer()
                Button("Exit demo") {
                    store.demoMode = false
                }
                .font(.footnote.weight(.semibold))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.tokens.accent.opacity(0.1)))
        }
        if let error = store.lastError {
            TMErrorBanner(error: error) { showDiagnostics = true }
            if store.isShowingCachedData || store.status != nil, let last = store.lastRefresh {
                Text("Showing data saved \(last.formatted(.relative(presentation: .named))).")
                    .font(.caption)
                    .foregroundStyle(theme.tokens.textSecondary)
                    .padding(.leading, 4)
            }
        }
    }

    // MARK: Hero

    private func heroCard(_ s: TMStatus) -> some View {
        let t = theme.tokens
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.selectedCar?.name ?? s.displayName ?? "Tesla")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(t.textPrimary)
                    Text(store.selectedCar?.displayModel ?? "")
                        .font(.subheadline)
                        .foregroundStyle(t.textSecondary)
                }
                Spacer()
                stateBadge(s)
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(TMFormat.percent(s.batteryLevel))
                    .font(.system(size: batteryFontSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(t.textPrimary)
                VStack(alignment: .leading, spacing: 0) {
                    Text(TMFormat.distance(s.ratedRangeKm ?? s.estRangeKm, miles: miles, digits: 0))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(t.textPrimary)
                    Text("rated range")
                        .font(.caption)
                        .foregroundStyle(t.textSecondary)
                }
                Spacer()
                if let usable = s.usableBatteryLevel, let level = s.batteryLevel, usable < level - 1 {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(Int(usable))%").font(.subheadline.weight(.semibold)).foregroundStyle(t.textPrimary)
                        Text("usable").font(.caption).foregroundStyle(t.textSecondary)
                    }
                    .accessibilityLabel("Usable battery \(Int(usable)) percent, lower because the pack is cold")
                }
            }

            TMBatteryBar(level: s.batteryLevel ?? 0, limit: s.chargeLimitSoc, charging: s.isCharging)

            if s.isCharging {
                chargingStrip(s)
            } else if s.pluggedIn == true {
                Label(s.chargingState.map { "Plugged in · \($0)" } ?? "Plugged in", systemImage: "powerplug.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(t.textSecondary)
            }
            if let limit = s.chargeLimitSoc {
                Text("Charge limit \(Int(limit))%")
                    .font(.caption)
                    .foregroundStyle(t.textSecondary)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [t.cardBGElevated, t.cardBG], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.border, lineWidth: 1))
    }

    private func chargingStrip(_ s: TMStatus) -> some View {
        let t = theme.tokens
        return HStack(spacing: 12) {
            Image(systemName: "bolt.fill")
                .foregroundStyle(t.success)
                .symbolEffect(.pulse, options: .repeating)
            VStack(alignment: .leading, spacing: 2) {
                Text("Charging" + (s.chargerPowerKW.map { String(format: " · %.0f kW", $0) } ?? ""))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(t.textPrimary)
                Text([
                    s.chargeEnergyAdded.map { String(format: "+%.1f kWh", $0) },
                    s.chargerVoltage.flatMap { v in s.chargerCurrent.map { "\(Int(v)) V · \(Int($0)) A" } },
                    s.chargerPhases.map { "\(Int($0))-phase" }
                ].compactMap { $0 }.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(t.textSecondary)
            }
            Spacer()
            if let hours = s.timeToFullHours, hours > 0 {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(TMFormat.duration(minutes: hours * 60)).font(.subheadline.weight(.semibold)).foregroundStyle(t.textPrimary)
                    Text("to limit").font(.caption).foregroundStyle(t.textSecondary)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.success.opacity(0.12)))
    }

    private func stateBadge(_ s: TMStatus) -> some View {
        let state = (s.state ?? "unknown").lowercased()
        let style: BrandBadge.Style
        let label: String
        if s.isCharging { style = .success; label = "Charging" }
        else if s.isDriving { style = .accent; label = "Driving" }
        else {
            switch state {
            case "online": style = .success; label = "Online"
            case "asleep", "suspended": style = .muted; label = "Asleep"
            case "offline": style = .danger; label = "Offline"
            case "updating": style = .warning; label = "Updating"
            default: style = .muted; label = state.capitalized
            }
        }
        return VStack(alignment: .trailing, spacing: 4) {
            BrandBadge(label, style: style)
            if let since = s.stateSince {
                Text("since \(since.formatted(.relative(presentation: .named)))")
                    .font(.caption2)
                    .foregroundStyle(theme.tokens.textSecondary)
            }
        }
    }

    // MARK: Controls

    private var controlRow: some View {
        HStack(spacing: 8) {
            Button {
                Task { await store.refresh() }
            } label: {
                TeslaControlButtonLabel(systemImage: store.isLoading ? "hourglass" : "arrow.clockwise", title: "Refresh", isActive: store.isLoading, diameter: 54)
            }
            Button { confirmWake = true } label: {
                TeslaControlButtonLabel(systemImage: "sun.max", title: "Wake", diameter: 54)
            }
            Menu {
                Button { run(.resumeLogging) } label: { Label("Resume logging", systemImage: "play.fill") }
                Button { run(.suspendLogging) } label: { Label("Let car sleep (suspend logging)", systemImage: "moon.zzz") }
            } label: {
                TeslaControlButtonLabel(systemImage: "moon.zzz", title: "Sleep", diameter: 54)
            }
            Button { showDiagnostics = true } label: {
                TeslaControlButtonLabel(systemImage: "stethoscope", title: "Diagnose", diameter: 54)
            }
            .disabled(store.demoMode)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 2)
    }

    private func run(_ command: TeslaMateStore.Command) {
        Task {
            let message = await store.send(command)
            showToast(message)
        }
    }

    // MARK: Location

    @ViewBuilder
    private func locationCard(_ s: TMStatus) -> some View {
        if let coordinate = s.coordinate {
            VStack(alignment: .leading, spacing: 0) {
                Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 900, longitudinalMeters: 900)), interactionModes: []) {
                    Marker(store.selectedCar?.name ?? "Car", systemImage: "car.fill", coordinate: coordinate)
                        .tint(theme.tokens.accent)
                }
                .frame(height: 150)
                .allowsHitTesting(false)
                .id("\(coordinate.latitude),\(coordinate.longitude)")

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.geofence ?? (s.isDriving ? "On the road" : "Parked"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.tokens.textPrimary)
                        if s.isDriving, let speed = s.speedKmh {
                            Text("\(TMFormat.speed(speed, miles: miles)) · \(s.powerKW.map { String(format: "%.0f kW", $0) } ?? "")")
                                .font(.caption).foregroundStyle(theme.tokens.textSecondary)
                        } else if let since = s.stateSince {
                            Text("Since \(since.tmShortDateTime)").font(.caption).foregroundStyle(theme.tokens.textSecondary)
                        }
                    }
                    Spacer()
                    Button {
                        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
                        item.name = store.selectedCar?.name ?? "My car"
                        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
                    } label: {
                        Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                }
                .padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.tokens.cardBG))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(theme.tokens.border, lineWidth: 1))
        }
    }

    // MARK: Tiles

    private func vehicleTiles(_ s: TMStatus) -> some View {
        let t = theme.tokens
        let openings = [
            s.doorsOpen == true ? "Doors" : nil,
            s.windowsOpen == true ? "Windows" : nil,
            s.trunkOpen == true ? "Trunk" : nil,
            s.frunkOpen == true ? "Frunk" : nil
        ].compactMap { $0 }
        return VStack(alignment: .leading, spacing: 8) {
            TMSectionHeader(title: "Vehicle", systemImage: "car")
            TMTileGrid(columns: 2) {
                TMMetricTile(title: "Security", value: s.locked.map { $0 ? "Locked" : "Unlocked" } ?? "—",
                             systemImage: s.locked == false ? "lock.open.fill" : "lock.fill",
                             caption: s.sentryMode == true ? "Sentry Mode on" : "Sentry Mode off",
                             tint: s.locked == false ? t.warning : nil, swatch: .clay)
                TMMetricTile(title: "Openings", value: openings.isEmpty ? "All closed" : openings.joined(separator: ", "),
                             systemImage: "door.left.hand.open",
                             tint: openings.isEmpty ? nil : t.warning, swatch: .slate)
                TMMetricTile(title: "Climate", value: s.climateOn == true ? "On" : "Off",
                             systemImage: "fan",
                             caption: "Inside \(TMFormat.temperature(s.insideTempC, fahrenheit: fahrenheit)) · Outside \(TMFormat.temperature(s.outsideTempC, fahrenheit: fahrenheit))", swatch: .moss)
                TMMetricTile(title: "Odometer", value: TMFormat.distance(s.odometerKm, miles: miles, digits: 0), systemImage: "speedometer", swatch: .ochre)
                TMMetricTile(title: "Software", value: s.version ?? "—", systemImage: "arrow.down.circle",
                             caption: s.updateAvailable == true ? "Update \(s.updateVersion ?? "") available" : "Up to date",
                             tint: s.updateAvailable == true ? t.success : nil, swatch: .lavender)
                TMMetricTile(title: "Range (est.)", value: TMFormat.distance(s.estRangeKm, miles: miles, digits: 0), systemImage: "gauge.with.dots.needle.33percent",
                             caption: s.idealRangeKm.map { "Ideal \(TMFormat.distance($0, miles: miles, digits: 0))" }, swatch: .clay)
            }
        }
    }

    @ViewBuilder
    private func tireCard(_ s: TMStatus) -> some View {
        if s.tpms.contains(where: { $0 != nil }) {
            let t = theme.tokens
            VStack(alignment: .leading, spacing: 8) {
                TMSectionHeader(title: "Tire pressure", systemImage: "circle.circle")
                HStack(spacing: 0) {
                    VStack(spacing: 32) {
                        tire(s.tpms[0], warning: s.tpmsWarnings[0], unit: s.tpmsUnit)
                        tire(s.tpms[2], warning: s.tpmsWarnings[2], unit: s.tpmsUnit)
                    }
                    Spacer()
                    Image(systemName: "car.top.radiowaves.rear.left.and.rear.right")
                        .font(.system(size: carIconSize, weight: .thin))
                        .foregroundStyle(t.textTertiary)
                    Spacer()
                    VStack(spacing: 32) {
                        tire(s.tpms[1], warning: s.tpmsWarnings[1], unit: s.tpmsUnit)
                        tire(s.tpms[3], warning: s.tpmsWarnings[3], unit: s.tpmsUnit)
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.border, lineWidth: 1))
            }
        }
    }

    private func tire(_ value: Double?, warning: Bool, unit: String) -> some View {
        VStack(spacing: 0) {
            Text(value.map { unit == "psi" ? String(format: "%.0f", $0) : String(format: "%.1f", $0) } ?? "—")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(warning ? theme.tokens.warning : theme.tokens.textPrimary)
            Text(unit).font(.caption2).foregroundStyle(theme.tokens.textSecondary)
        }
        .frame(width: 64)
    }

    // MARK: Week summary

    @ViewBuilder
    private var weekSummary: some View {
        let since = Date().addingTimeInterval(-7 * 86_400)
        let drives = store.drives.filter { ($0.start ?? .distantPast) >= since }
        let charges = store.charges.filter { ($0.start ?? .distantPast) >= since }
        if !drives.isEmpty || !charges.isEmpty {
            let summary = TMPeriodSummary(drives: drives, charges: charges, parked: [], settings: prefs.costSettings)
            VStack(alignment: .leading, spacing: 8) {
                TMSectionHeader(title: "Last 7 days", systemImage: "calendar")
                NavigationLink {
                    TeslaMatePeriodSummaryView()
                } label: {
                    TMTileGrid(columns: 2) {
                        TMMetricTile(title: "Driven", value: TMFormat.distance(summary.distanceKm, miles: miles, digits: 0), systemImage: "road.lanes", caption: "\(summary.driveCount) drives", swatch: .slate)
                        TMMetricTile(title: "Efficiency", value: TMFormat.consumption(summary.averageWhPerKm, miles: miles), systemImage: "leaf", swatch: .moss)
                        TMMetricTile(title: "Charged", value: TMFormat.energy(summary.energyAddedKWh, digits: 0), systemImage: "bolt.fill", caption: "\(summary.chargeCount) sessions · \(TMFormat.currency(summary.chargingCost))", swatch: .ochre)
                        TMMetricTile(title: "Saved vs gas", value: TMFormat.currency(summary.gasSavings), systemImage: "fuelpump.slash", tint: theme.tokens.success, swatch: .clay)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Explore

    private var exploreSection: some View {
        let latestDrive = store.drives.first
        let latestCharge = store.charges.first
        return VStack(alignment: .leading, spacing: 8) {
            TMSectionHeader(title: "Explore", systemImage: "square.grid.2x2")
            NavigationLink { TeslaMateDrivesView() } label: {
                TMNavCard(title: "Drives", subtitle: latestDrive.map { "Latest: \(TMFormat.distance($0.distanceKm, miles: miles)) · \($0.start?.tmDayTitle ?? "")" } ?? "Route maps, speed and power charts, gas savings", systemImage: "road.lanes")
            }
            NavigationLink { TeslaMateChargesView() } label: {
                TMNavCard(title: "Charging", subtitle: latestCharge.map { "Latest: \(TMFormat.energy($0.energyAdded)) at \($0.address ?? "unknown") · \($0.start?.tmDayTitle ?? "")" } ?? "Charge curves, AC vs DC, costs", systemImage: "bolt.car", tint: theme.tokens.success)
            }
            NavigationLink { TeslaMateBatteryView() } label: {
                TMNavCard(title: "Battery", subtitle: store.batteryHealth?.healthPercent.map { String(format: "%.1f%% health", $0) + (store.batteryHealth?.isEstimated == true ? " (estimated)" : "") } ?? "Health, capacity, and state-of-charge trends", systemImage: "battery.100percent", tint: .green)
            }
            NavigationLink { TeslaMateTimelineView() } label: {
                TMNavCard(title: "Timeline & vampire drain", subtitle: "Drives, charges, and parked stretches, with the battery lost while parked", systemImage: "clock.arrow.circlepath", tint: .purple)
            }
            NavigationLink { TeslaMatePeriodSummaryView() } label: {
                TMNavCard(title: "Period summary", subtitle: "Distance, energy, cost, and savings for any time range", systemImage: "chart.bar.xaxis", tint: .blue)
            }
            NavigationLink { TeslaMateEfficiencyView() } label: {
                TMNavCard(title: "Efficiency vs temperature", subtitle: "See how cold and heat change your Wh per \(miles ? "mile" : "km")", systemImage: "thermometer.snowflake", tint: .cyan)
            }
            NavigationLink { TeslaMateGeofenceCostView() } label: {
                TMNavCard(title: "Costs by location", subtitle: "Charging spend and cost per kWh for home, work, and Superchargers", systemImage: "mappin.and.ellipse", tint: .orange)
            }
            NavigationLink { TeslaMateUpdatesView() } label: {
                TMNavCard(title: "Software updates", subtitle: store.updates.first.map { "Installed \($0.version)" } ?? "Firmware history and install times", systemImage: "arrow.down.app", tint: .teal)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Tools

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            TMSectionHeader(title: "Tools", systemImage: "wrench.and.screwdriver")
            Button {
                let count = store.importCharges(into: importedSessionStore)
                showToast(count == 0 ? "No new charges to import" : "Imported \(count) charging sessions")
            } label: {
                TMNavCard(title: "Import charges into history", subtitle: "Adds \(store.charges.count) TeslaMate sessions to the app's charging analytics. Duplicates are skipped.", systemImage: "tray.and.arrow.down.fill")
            }
            .disabled(store.charges.isEmpty)

            Toggle(isOn: $liveActivitiesEnabled) {
                Label("Live Activity while charging", systemImage: "bolt.badge.clock")
                    .font(.subheadline.weight(.medium))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.tokens.cardBG))
            .onChange(of: liveActivitiesEnabled) { _, enabled in
                if !enabled { Task { await ChargeLiveActivityManager.shared.end() } }
            }

            NavigationLink { TeslaMateConnectionView() } label: {
                TMNavCard(title: "Connection, alerts & units", subtitle: store.demoMode ? "Demo mode" : (store.normalizedBaseURL.isEmpty ? "Not connected" : store.normalizedBaseURL), systemImage: "gearshape")
            }
            NavigationLink { DirectConnectionSetupWizardView() } label: {
                TMNavCard(title: "Setup guide", subtitle: "TeslaMate, TeslaMateApi, MyTeslaMate, and remote access", systemImage: "book")
            }
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        VStack(spacing: 4) {
            if let last = store.lastRefresh {
                Text("Updated \(last.formatted(.relative(presentation: .named)))")
            }
            if !store.unsupported.isEmpty {
                Text("Not supported by this server: \(store.unsupported.sorted().joined(separator: ", ")). Updating TeslaMateApi adds them.")
                    .multilineTextAlignment(.center)
            }
        }
        .font(.caption2)
        .foregroundStyle(theme.tokens.textSecondary)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    // MARK: Toast

    @ViewBuilder
    private var toastView: some View {
        if let toast {
            Text(toast)
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 16)
                .padding(.horizontal, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func showToast(_ message: String) {
        withAnimation { toast = message }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation { if toast == message { toast = nil } }
        }
    }
}
