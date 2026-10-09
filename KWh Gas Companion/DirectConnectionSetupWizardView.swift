//
//  DirectConnectionSetupWizardView.swift
//  KWh Gas Companion
//
//  TeslaMate setup guide for direct and proxy-backed connections.
//

import SwiftUI
import UIKit

@MainActor
struct DirectConnectionSetupWizardView: View {
    @State private var step: DirectConnectionWizardStep = .welcome

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    wizardHeader
                    step.header
                    step.content { next in
                        step = next
                    }
                }
                .padding(16)
            }

            Divider()

            HStack(spacing: 12) {
                Button("Back") {
                    step = step.previous ?? step
                }
                .buttonStyle(.bordered)
                .disabled(step.previous == nil)

                Spacer()

                if let next = step.next {
                    Button(step.nextTitle) {
                        step = next
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("Done") {
                        step = .welcome
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(16)
        }
        .navigationTitle("Connection Setup")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var wizardHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.secondary)
                Text("Setup Guide")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if let progress = step.progress {
                WizardProgressView(current: progress.current, total: progress.total)
            }
        }
    }
}

@MainActor
private enum DirectConnectionWizardStep {
    case welcome
    case choosePath
    case selfHosted
    case hostedProxy
    case remoteAccess
    case troubleshooting

    struct Progress {
        let current: Int
        let total: Int
    }

    var previous: DirectConnectionWizardStep? {
        switch self {
        case .welcome: return nil
        case .choosePath: return .welcome
        case .selfHosted, .hostedProxy: return .choosePath
        case .remoteAccess: return .selfHosted
        case .troubleshooting: return .choosePath
        }
    }

    var next: DirectConnectionWizardStep? {
        switch self {
        case .welcome: return .choosePath
        case .selfHosted: return .remoteAccess
        case .remoteAccess, .hostedProxy: return .troubleshooting
        case .choosePath, .troubleshooting: return nil
        }
    }

    var nextTitle: String {
        switch self {
        case .welcome: return "Continue"
        case .selfHosted: return "Remote access"
        case .remoteAccess, .hostedProxy: return "Troubleshooting"
        default: return "Next"
        }
    }

    var progress: Progress? {
        switch self {
        case .welcome: return .init(current: 1, total: 4)
        case .choosePath: return .init(current: 2, total: 4)
        case .selfHosted, .hostedProxy: return .init(current: 3, total: 4)
        case .remoteAccess: return .init(current: 3, total: 4)
        case .troubleshooting: return .init(current: 4, total: 4)
        }
    }

    @ViewBuilder
    var header: some View {
        switch self {
        case .welcome:
            WizardHeader(title: "TeslaMate setup", subtitle: "The app reads your data through TeslaMateApi, a small companion service that runs next to TeslaMate. Nothing goes through a third-party cloud.")
        case .choosePath:
            WizardHeader(title: "How do you run TeslaMate?", subtitle: "Pick the option that matches your setup. You can change it later in Connection settings.")
        case .selfHosted:
            WizardHeader(title: "Add TeslaMateApi", subtitle: "Run TeslaMateApi on the same machine or Docker network as TeslaMate. It reads the TeslaMate database and MQTT broker.")
        case .hostedProxy:
            WizardHeader(title: "MyTeslaMate", subtitle: "MyTeslaMate hosts TeslaMate for you and includes a TeslaMate API. It always uses username and password (Basic) sign-in.")
        case .remoteAccess:
            WizardHeader(title: "Reach it from anywhere", subtitle: "On your home Wi-Fi a local address works. To connect away from home, pick one of these secure options instead of opening a port.")
        case .troubleshooting:
            WizardHeader(title: "Test & troubleshoot", subtitle: "Save your connection, then run Diagnostics. It checks each step and tells you exactly what to fix.")
        }
    }

    @ViewBuilder
    func content(onJump: @escaping (DirectConnectionWizardStep) -> Void) -> some View {
        switch self {
        case .welcome:
            VStack(alignment: .leading, spacing: 12) {
                WizardOptionCard(
                    title: "Set up the connection",
                    subtitle: "About 5 minutes if TeslaMate is already running.",
                    systemImage: "server.rack",
                    primary: true,
                    action: { onJump(.choosePath) }
                )
                WizardBulletList(items: [
                    "TeslaMate already running and logging your car (docs.teslamate.org).",
                    "Access to the machine where TeslaMate runs, to add one Docker container.",
                    "Or a MyTeslaMate account, which includes everything."
                ])
                NavigationLink {
                    TeslaMateConnectionView()
                } label: {
                    Label("Just exploring? Turn on demo mode", systemImage: "play.rectangle")
                        .font(.footnote.weight(.semibold))
                }
            }
        case .choosePath:
            VStack(alignment: .leading, spacing: 12) {
                WizardOptionCard(
                    title: "I host TeslaMate myself",
                    subtitle: "Docker on a NAS, Raspberry Pi, Home Assistant, or a server.",
                    systemImage: "server.rack",
                    primary: true,
                    action: { onJump(.selfHosted) }
                )
                WizardOptionCard(
                    title: "I use MyTeslaMate",
                    subtitle: "Hosted TeslaMate with a built-in API.",
                    systemImage: "cloud.fill",
                    primary: false,
                    action: { onJump(.hostedProxy) }
                )
                WizardOptionCard(
                    title: "It's set up but won't connect",
                    subtitle: "Common errors and how to fix them.",
                    systemImage: "stethoscope",
                    primary: false,
                    action: { onJump(.troubleshooting) }
                )
            }
        case .selfHosted:
            VStack(alignment: .leading, spacing: 12) {
                Text("1. Add this service to TeslaMate's docker-compose.yml")
                    .font(.headline)
                WizardCodeBlock(code: """
                  teslamateapi:
                    image: tobiasehlert/teslamateapi:latest
                    restart: always
                    depends_on:
                      - database
                    environment:
                      - DATABASE_USER=teslamate
                      - DATABASE_PASS=<your database password>
                      - DATABASE_NAME=teslamate
                      - DATABASE_HOST=database
                      - MQTT_HOST=mosquitto
                      - TZ=America/New_York
                      - API_TOKEN=<32+ random characters>
                      # Optional, for Wake and Sleep buttons:
                      # - ENABLE_COMMANDS=true
                      # - COMMANDS_WAKE=true
                      # - COMMANDS_LOGGING=true
                    ports:
                      - 8080:8080
                """)
                Text("2. Start it")
                    .font(.headline)
                WizardCodeBlock(code: "docker compose up -d teslamateapi")
                Text("3. Connect the app")
                    .font(.headline)
                WizardBulletList(items: [
                    "Server URL: http://<server IP>:8080 on your home network.",
                    "Sign-in: API token. Paste the same API_TOKEN value.",
                    "Use the database password and MQTT host names from your existing TeslaMate compose file.",
                    "Tip: generate a token with: openssl rand -hex 24"
                ])
                NavigationLink {
                    TeslaMateConnectionView()
                } label: {
                    Label("Open connection settings", systemImage: "link")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        case .hostedProxy:
            VStack(alignment: .leading, spacing: 12) {
                WizardBulletList(items: [
                    "In MyTeslaMate, open the TeslaMate API add-on panel.",
                    "Copy the API URL (it starts with https://).",
                    "Copy the username and password or token shown there.",
                    "In the app, choose Sign-in: Username & password, then paste both.",
                    "Save & connect. Authentication is always required for MyTeslaMate."
                ])
                Text("Never share these credentials. They give full access to your TeslaMate data.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                NavigationLink {
                    TeslaMateConnectionView()
                } label: {
                    Label("Open connection settings", systemImage: "link")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        case .remoteAccess:
            VStack(alignment: .leading, spacing: 12) {
                WizardOptionInfo(title: "Tailscale or WireGuard VPN", detail: "Easiest and most private. Install the VPN on the server and on this device, then use the server's VPN address, e.g. http://100.x.y.z:8080.", systemImage: "network.badge.shield.half.filled")
                WizardOptionInfo(title: "Cloudflare Tunnel", detail: "Gives you https://teslamate.yourdomain.com without opening ports. Point the tunnel at http://teslamateapi:8080. If you add Cloudflare Access, allow the app with a service token or bypass rule for /api.", systemImage: "cloud")
                WizardOptionInfo(title: "Reverse proxy", detail: "Traefik, Caddy, or nginx with a Let's Encrypt certificate. If the proxy adds its own login, choose Username & password in the app.", systemImage: "arrow.triangle.branch")
                Text("Avoid forwarding port 8080 straight to the internet. If you must, always keep API_TOKEN set and use HTTPS.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .troubleshooting:
            VStack(alignment: .leading, spacing: 12) {
                WizardOptionInfo(title: "401 or 403 Unauthorized", detail: "The token or password doesn't match. TeslaMateApi tokens must be at least 32 characters. MyTeslaMate needs Username & password sign-in.", systemImage: "lock.trianglebadge.exclamationmark")
                WizardOptionInfo(title: "404 Not Found", detail: "The URL points at the wrong service. Use TeslaMateApi's port (8080), not TeslaMate (4000) or Grafana (3000).", systemImage: "questionmark.folder")
                WizardOptionInfo(title: "Timed out or can't connect", detail: "You're probably away from home. Connect over your VPN, or set up a Cloudflare Tunnel.", systemImage: "wifi.exclamationmark")
                WizardOptionInfo(title: "Drives work, but no live status", detail: "TeslaMateApi can't reach MQTT. Set MQTT_HOST (and MQTT_USERNAME / MQTT_PASSWORD, if used) to match TeslaMate's Mosquitto broker.", systemImage: "antenna.radiowaves.left.and.right.slash")
                WizardOptionInfo(title: "Wake or Sleep buttons fail", detail: "Commands are off by default. Set ENABLE_COMMANDS=true plus COMMANDS_WAKE / COMMANDS_LOGGING on TeslaMateApi.", systemImage: "hand.raised")
                WizardOptionInfo(title: "No battery health", detail: "Older TeslaMateApi builds lack the battery-health endpoint. Pull the latest image, or the app estimates health from your charges.", systemImage: "battery.25percent")
                NavigationLink {
                    TeslaMateDiagnosticsView()
                } label: {
                    Label("Run diagnostics now", systemImage: "stethoscope")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

private struct WizardHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.title2.weight(.bold))
            Text(subtitle)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct WizardOptionInfo: View {
    let title: String
    let detail: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.headline)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.thinMaterial))
    }
}

private struct WizardCodeBlock: View {
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.85)))
            .foregroundStyle(.white)

            Button {
                UIPasteboard.general.string = code
                copied = true
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.caption.weight(.semibold))
            }
        }
    }
}

private struct WizardProgressView: View {
    let current: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: Double(current), total: Double(total))
            Text("Step \(current) of \(total)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct WizardOptionCard: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let primary: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.headline)
                    .frame(width: 28)
                    .foregroundStyle(primary ? .white : .primary)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(primary ? .white : .primary)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(primary ? Color.white.opacity(0.82) : .secondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(primary ? Color.white.opacity(0.82) : .secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
        }
        .buttonStyle(.plain)
    }

    private var background: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(primary ? AnyShapeStyle(.tint) : AnyShapeStyle(.thinMaterial))
    }
}

private struct WizardBulletList: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.tint)
                    Text(item)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.thinMaterial)
        )
    }
}
