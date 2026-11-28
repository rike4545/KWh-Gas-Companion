//
//  TeslaMateConnectionView.swift
//  KWh Gas Companion
//
//  Server connection (TeslaMateApi / MyTeslaMate), auth method, units, cost
//  assumptions, alerts, and step-by-step connection diagnostics.
//

import SwiftUI
import UIKit

@MainActor
struct TeslaMateConnectionView: View {
    @ObservedObject private var store = TeslaMateStore.shared
    @AppStorage("direct_connection.distance_unit") private var distanceUnit: String = ""
    @AppStorage("teslamate.live_polling") private var livePolling = true
    @AppStorage("teslamate.live_interval") private var liveInterval: Double = 30
    @AppStorage(TMNotifier.chargingKey) private var notifyCharging = false
    @AppStorage(TMNotifier.drivingKey) private var notifyDriving = false
    @AppStorage(TMNotifier.lowBatteryKey) private var notifyLowBattery = false
    @AppStorage(TMNotifier.lowBatteryThresholdKey) private var lowBatteryThreshold: Double = 20
    @AppStorage(TMNotifier.updateKey) private var notifyUpdate = false
    @AppStorage("teslamate.home_rate") private var homeRate: Double = 0.15
    @AppStorage("teslamate.gas_price") private var gasPrice: Double = 3.80
    @AppStorage("teslamate.ice_mpg") private var iceMPG: Double = 28

    @State private var showDiagnostics = false
    @State private var confirmClear = false
    @State private var savedFlash = false
    @State private var showToken = false

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $store.demoMode) {
                    Label("Demo mode", systemImage: "play.rectangle")
                }
                .onChange(of: store.demoMode) { _, _ in
                    Task { await store.refresh() }
                }
            } footer: {
                Text("Explore every screen with sample data, no server needed.")
            }

            Section {
                TextField("https://teslamate.example.com", text: $store.baseURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                    .textContentType(.URL)

                Picker("Sign-in", selection: $store.authMode) {
                    ForEach(TeslaMateAuthMode.allCases) { Text($0.title).tag($0) }
                }

                switch store.authMode {
                case .bearer, .queryToken:
                    HStack {
                        Group {
                            if showToken {
                                TextField("API_TOKEN", text: $store.token)
                            } else {
                                SecureField("API_TOKEN", text: $store.token)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        Button {
                            showToken.toggle()
                        } label: {
                            Image(systemName: showToken ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(showToken ? "Hide token" : "Show token")
                    }
                    if !store.token.isEmpty && store.auth.cleanToken.count < 32 {
                        Label("TeslaMateApi requires a token of at least 32 characters.", systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                case .basic:
                    TextField("Username", text: $store.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.username)
                    SecureField("Password or token", text: $store.password)
                        .textContentType(.password)
                case .none:
                    EmptyView()
                }
            } header: {
                Text("TeslaMate server")
            } footer: {
                Text(store.authMode.help + "\n\nExamples: http://192.168.1.20:8080 on your home Wi-Fi, or https://teslamate.example.com through a Cloudflare Tunnel, Tailscale, or a reverse proxy. For MyTeslaMate, use the API URL and credentials from its add-on panel.")
            }

            Section {
                Button {
                    store.save()
                    savedFlash = true
                    Task {
                        await store.refresh()
                        if store.lastError != nil { showDiagnostics = true }
                    }
                } label: {
                    HStack {
                        Label(savedFlash ? "Saved" : "Save & connect", systemImage: savedFlash ? "checkmark.circle.fill" : "link")
                        Spacer()
                        if store.isLoading { ProgressView() }
                    }
                }
                .disabled(store.normalizedBaseURL.isEmpty || !store.auth.hasCredentials)

                Button {
                    store.save()
                    showDiagnostics = true
                } label: {
                    Label("Run diagnostics", systemImage: "stethoscope")
                }
                .disabled(store.normalizedBaseURL.isEmpty)

                if let error = store.lastError, !store.demoMode {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(error.errorDescription ?? "Connection error").font(.footnote.weight(.semibold)).foregroundStyle(.red)
                        if let hint = error.recoverySuggestion {
                            Text(hint).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else if let last = store.lastRefresh, !store.demoMode, !store.cars.isEmpty {
                    Label("Connected · \(store.cars.count) vehicle\(store.cars.count == 1 ? "" : "s") · \(last.formatted(.relative(presentation: .named)))", systemImage: "checkmark.seal.fill")
                        .font(.footnote)
                        .foregroundStyle(.green)
                }
            } footer: {
                if let saved = store.lastSavedAt {
                    Text("Saved \(saved.formatted(date: .abbreviated, time: .shortened)). Credentials are stored in the iOS Keychain.")
                }
            }

            if store.cars.count > 1 {
                Section("Vehicle") {
                    Picker("Vehicle", selection: Binding(get: { store.selectedCarID ?? -1 }, set: { store.selectedCarID = $0 })) {
                        ForEach(store.cars) { car in
                            Text("\(car.name) · \(car.displayModel)").tag(car.id)
                        }
                    }
                }
            }

            Section {
                Picker("History to load", selection: $store.historyDays) {
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                    Text("1 year").tag(365)
                    Text("2 years").tag(730)
                    Text("5 years").tag(1825)
                }
                Toggle("Live updates while open", isOn: $livePolling)
                if livePolling {
                    Stepper("Every \(Int(liveInterval)) s", value: $liveInterval, in: 15...300, step: 15)
                }
            } header: {
                Text("Data")
            } footer: {
                Text("Longer history takes longer to load on slow connections. Live updates poll only the status endpoint.")
            }

            Section("Units") {
                Picker("Distance", selection: $distanceUnit) {
                    Text("Automatic").tag("")
                    Text("Miles").tag("mi")
                    Text("Kilometers").tag("km")
                }
            }

            Section {
                LabeledContent("Home electricity") {
                    TextField("0.15", value: $homeRate, format: .number.precision(.fractionLength(2...3)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90)
                    Text("/kWh").foregroundStyle(.secondary)
                }
                LabeledContent("Gas price") {
                    TextField("3.80", value: $gasPrice, format: .number.precision(.fractionLength(2)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90)
                    Text("/gal").foregroundStyle(.secondary)
                }
                LabeledContent("Gas car MPG") {
                    TextField("28", value: $iceMPG, format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90)
                }
            } header: {
                Text("Cost & gas comparison")
            } footer: {
                Text("Used for charges without a cost in TeslaMate and for per-drive gas savings. Set costs per geofence in TeslaMate to get exact figures.")
            }

            Section {
                Toggle("Charging started or finished", isOn: $notifyCharging)
                Toggle("Drive started", isOn: $notifyDriving)
                Toggle("Low battery", isOn: $notifyLowBattery)
                if notifyLowBattery {
                    Stepper("Below \(Int(lowBatteryThreshold))%", value: $lowBatteryThreshold, in: 5...50, step: 5)
                }
                Toggle("Software update available", isOn: $notifyUpdate)
            } header: {
                Text("Alerts")
            } footer: {
                Text("Alerts are checked each time the app refreshes TeslaMate data, including live updates while it's open.")
            }
            .onChange(of: [notifyCharging, notifyDriving, notifyLowBattery, notifyUpdate]) { _, values in
                if values.contains(true) {
                    Task { _ = await TMNotifier.requestAuthorization() }
                }
            }

            Section {
                NavigationLink {
                    DirectConnectionSetupWizardView()
                } label: {
                    Label("Setup guide", systemImage: "book")
                }
                Link(destination: URL(string: "https://github.com/tobiasehlert/teslamateapi")!) {
                    Label("TeslaMateApi on GitHub", systemImage: "arrow.up.right.square")
                }
                Link(destination: URL(string: "https://docs.teslamate.org")!) {
                    Label("TeslaMate documentation", systemImage: "arrow.up.right.square")
                }
                if let grafana = store.globalSettings?.grafanaURL, let url = URL(string: grafana) {
                    Link(destination: url) {
                        Label("Open your Grafana dashboards", systemImage: "chart.xyaxis.line")
                    }
                }
            } header: {
                Text("Help")
            }

            Section {
                Button("Remove connection", role: .destructive) { confirmClear = true }
            }
        }
        .navigationTitle("Connection")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showDiagnostics) {
            NavigationStack { TeslaMateDiagnosticsView() }
        }
        .confirmationDialog("Remove the TeslaMate connection?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { store.clearConnection() }
        } message: {
            Text("This deletes the server URL, credentials, and cached data from this device. Charges you imported stay in your history.")
        }
        .onChange(of: store.baseURL) { _, _ in savedFlash = false }
        .onChange(of: store.authMode) { _, _ in savedFlash = false }
    }
}

// MARK: - Diagnostics

@MainActor
struct TeslaMateDiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = TeslaMateStore.shared
    @State private var copied = false

    var body: some View {
        List {
            Section {
                ForEach(store.diagnostics) { step in
                    HStack(alignment: .top, spacing: 12) {
                        icon(step.outcome)
                            .font(.title3)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(step.title).font(.subheadline.weight(.semibold))
                                Spacer()
                                if let ms = step.latencyMs {
                                    Text("\(ms) ms").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                }
                            }
                            Text(step.detail).font(.footnote).foregroundStyle(.secondary)
                            if let hint = step.hint {
                                Text(hint).font(.caption).foregroundStyle(.orange)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                if store.isDiagnosing {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Checking…").foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(summary)
            }

            Section {
                Button {
                    UIPasteboard.general.string = store.diagnosticsReport
                    copied = true
                } label: {
                    Label(copied ? "Copied" : "Copy report for support", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .disabled(store.diagnostics.isEmpty)
                ShareLink(item: store.diagnosticsReport) {
                    Label("Share report", systemImage: "square.and.arrow.up")
                }
                .disabled(store.diagnostics.isEmpty)
            } footer: {
                Text("The report includes the host name and results only. Your token and password are never included.")
            }
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done", systemImage: "checkmark") { dismiss() }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await store.runDiagnostics() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(store.isDiagnosing)
                .accessibilityLabel("Run again")
            }
        }
        .task { await store.runDiagnostics() }
    }

    private var summary: String {
        if store.isDiagnosing { return "Running checks" }
        if store.diagnostics.contains(where: { $0.outcome == .fail }) { return "Problems found" }
        if store.diagnostics.contains(where: { $0.outcome == .warn }) { return "Connected, with warnings" }
        return store.diagnostics.isEmpty ? "" : "All checks passed"
    }

    @ViewBuilder
    private func icon(_ outcome: TMDiagnosticStep.Outcome) -> some View {
        switch outcome {
        case .pass: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .warn: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .fail: Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
        case .skipped: Image(systemName: "minus.circle").foregroundStyle(.secondary)
        }
    }
}
