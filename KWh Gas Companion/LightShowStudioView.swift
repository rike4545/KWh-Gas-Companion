//
//  LightShowStudioView.swift
//  KWh Gas Companion / My KWh Companion
//
//  Native entry point for the Pulse Garage Light Show Studio.
//  The studio itself runs in an in-app web view so the app does not need to
//  reimplement beat detection, sequencing, or USB export.
//
//  Swift 6 • iOS 17+
//

import SwiftUI
import WebKit

@MainActor
struct LightShowStudioView: View {

    // MARK: - Constants

    private static let studioURL = URL(string: "https://pulse-garage.com/")!
    private static let communityURL = URL(string: "https://www.reddit.com/r/TeslaLightShow/comments/1xqf253/free_lightshow_tool/")!

    private static let features: [(icon: String, text: String)] = [
        ("waveform", "Import a WAV or MP3 file. The studio estimates the beat, and you can adjust it by hand."),
        ("car.fill", "Choose your Tesla model and installed light equipment."),
        ("bolt.fill", "Pick an energy style: High energy, Balanced, or Smooth."),
        ("slider.horizontal.3", "Fine-tune with a phrase editor and a timeline for hand-editing lights."),
        ("eye", "Preview the show from front, rear, and top views."),
        ("externaldrive.fill", "Export a USB ZIP with the light show file and matching audio, then check the USB folder.")
    ]

    private static let steps: [String] = [
        "Tap Open Light Show Studio below.",
        "Add your song as a WAV or MP3 file.",
        "Confirm the beat, or adjust it by hand.",
        "Select your Tesla model and equipment, then choose an energy style.",
        "Generate the show, preview it, and make any edits.",
        "Export the USB ZIP and copy it to a USB drive for your Tesla."
    ]

    private static let supportedVehicles = "Model 3, Model Y, Model S and X (2021+), and Cybertruck."

    // MARK: - State

    @State private var showStudio = false

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ZStack {
                LightShowBackground().ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        headerCard
                        openCard
                        featuresCard
                        stepsCard
                        vehiclesCard
                        communityCard
                        privacyFootnote
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Light Show Studio")
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(isPresented: $showStudio) {
                LightShowWebContainer(url: Self.studioURL, title: "Light Show Studio") {
                    showStudio = false
                }
            }
        }
    }

    // MARK: - Cards

    private var headerCard: some View {
        LightShowCard {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .frame(width: 54, height: 54)
                    Image(systemName: "music.note.list")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.purple)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Light Show Studio")
                        .font(.title3.weight(.semibold))
                    Text("Build a Tesla light show that moves to your music. Free to use.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var openCard: some View {
        LightShowCard {
            Button {
                showStudio = true
            } label: {
                HStack {
                    Image(systemName: "play.circle.fill")
                        .font(.title2)
                    Text("Open Light Show Studio")
                        .font(.headline)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the studio inside the app")
        }
    }

    private var featuresCard: some View {
        LightShowCard(title: "What you can do") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(Self.features.enumerated()), id: \.offset) { _, feature in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: feature.icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.purple)
                            .frame(width: 24)
                        Text(feature.text)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var stepsCard: some View {
        LightShowCard(title: "How it works") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color.purple))
                        Text(step)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var vehiclesCard: some View {
        LightShowCard(title: "Supported vehicles") {
            Text(Self.supportedVehicles)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var communityCard: some View {
        LightShowCard(title: "Community") {
            Link(destination: Self.communityURL) {
                HStack(spacing: 12) {
                    Image(systemName: "text.bubble.fill")
                        .foregroundStyle(.orange)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Free light show tool thread")
                            .font(.callout.weight(.semibold))
                        Text("r/TeslaLightShow on Reddit")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right.square")
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
        }
    }

    private var privacyFootnote: some View {
        Text("Light Show Studio is a third-party website that opens inside the app. Its privacy practices are its own, so check pulse-garage.com before importing audio you want to keep private.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

// MARK: - Web container

/// Full-screen in-app browser for the studio. Uses WKWebView so the page can
/// use file inputs (audio import) and Web Audio like it does in Safari.
private struct LightShowWebContainer: View {
    let url: URL
    let title: String
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            LightShowWebView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done", systemImage: "checkmark", action: onClose)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Link(destination: url) {
                            Image(systemName: "safari")
                        }
                        .accessibilityLabel("Open in Safari")
                    }
                }
        }
    }
}

private struct LightShowWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}

// MARK: - Styling shells (file-local)

private struct LightShowBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color.black, Color(white: 0.12)]
                : [Color(white: 0.98), Color(white: 0.92)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct LightShowCard<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title).font(.headline)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        )
    }
}

#Preview {
    LightShowStudioView()
}
