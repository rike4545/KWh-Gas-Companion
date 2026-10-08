//
//  TeslaMateTonightView.swift
//  KWh Gas Companion
//
//  Calm, single-colour "Tonight" focus screen: Sparky in the middle, a short
//  checklist from live status, and pips showing how much is already done.
//

import SwiftUI

/// Compact card on the TeslaMate home screen that shows Sparky's mood and opens the Tonight check.
struct SparkyStatusCard: View {
    @Environment(\.brandTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    let status: TMStatus
    var onOpen: () -> Void

    var body: some View {
        let mood = SparkyMood.from(status)
        let checks = TMTonightCheck.make(status)
        let done = checks.filter(\.done).count
        let ink = SproutPalette.onFocus(scheme)
        Button(action: onOpen) {
            HStack(spacing: 12) {
                SparkyMascot(mood: mood, size: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tonight's check")
                        .font(.headline)
                        .foregroundStyle(ink)
                    Text(checks.isEmpty ? mood.caption : (done == checks.count ? "All set. \(mood.caption)" : "\(done) of \(checks.count) done"))
                        .font(.footnote)
                        .foregroundStyle(ink.opacity(0.85))
                        .lineLimit(2)
                    if !checks.isEmpty {
                        SproutPips(done: done, total: checks.count, size: 13, emptyColor: ink.opacity(0.35))
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ink.opacity(0.8))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SproutPalette.focus(scheme)))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the tonight checklist")
    }
}

/// Full-screen focus view in one calm sage colour.
struct TeslaMateTonightView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var store = TeslaMateStore.shared

    var body: some View {
        let status = store.status ?? TMStatus()
        let checks = TMTonightCheck.make(status)
        let done = checks.filter(\.done).count
        let allDone = !checks.isEmpty && done == checks.count
        let mood: SparkyMood = allDone ? (status.isCharging ? .charging : .happy) : SparkyMood.from(store.status)
        let ink = SproutPalette.onFocus(scheme)

        ZStack(alignment: .top) {
            SproutPalette.focus(scheme).ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Spacer()
                        Text("TONIGHT · " + Date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).uppercased())
                            .font(.caption.weight(.semibold))
                            .tracking(1.6)
                            .foregroundStyle(ink.opacity(0.85))
                        Spacer()
                    }
                    .overlay(alignment: .trailing) {
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.body.weight(.medium))
                                .foregroundStyle(ink)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Close")
                    }

                    Text(headline(allDone: allDone, checks: checks, carName: store.selectedCar?.name))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(ink)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)

                    SparkyMascot(mood: mood, size: 168)
                        .padding(.vertical, 6)

                    if !checks.isEmpty {
                        VStack(spacing: 8) {
                            SproutPips(done: done, total: checks.count, size: 20, emptyColor: ink.opacity(0.3))
                            Text("\(done) of \(checks.count) done")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(ink.opacity(0.9))
                        }

                        VStack(spacing: 0) {
                            ForEach(Array(checks.enumerated()), id: \.element.id) { index, check in
                                row(check)
                                if index < checks.count - 1 {
                                    Rectangle().fill(SproutPalette.ink.opacity(0.08)).frame(height: 1).padding(.leading, 56)
                                }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SproutPalette.offWhite))
                    } else {
                        Text("Live status isn't available yet, so there's nothing to check. Pull to refresh on the previous screen.")
                            .font(.footnote)
                            .foregroundStyle(ink.opacity(0.85))
                            .multilineTextAlignment(.center)
                    }

                    if let last = store.lastRefresh {
                        Text("Updated \(last.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(ink.opacity(0.85))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { await store.refresh(liveOnly: true) }
        }
        .sensoryFeedback(.success, trigger: allDone)
    }

    private func headline(allDone: Bool, checks: [TMTonightCheck], carName: String?) -> String {
        let car = carName ?? "Your car"
        if checks.isEmpty { return "Hi there" }
        if allDone { return "\(car) is all set for tonight" }
        let open = checks.count - checks.filter(\.done).count
        return open == 1 ? "One thing left before bed" : "\(open) things to check before bed"
    }

    private func row(_ check: TMTonightCheck) -> some View {
        HStack(spacing: 12) {
            Image(systemName: check.systemImage)
                .font(.body.weight(.medium))
                .foregroundStyle(SproutPalette.inkSecondary)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(check.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SproutPalette.ink)
                Text(check.detail)
                    .font(.caption)
                    .foregroundStyle(SproutPalette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            ZStack {
                Circle()
                    .strokeBorder(check.done ? SproutPalette.sageDeep : SproutPalette.ink.opacity(0.35), lineWidth: 2)
                    .background(Circle().fill(check.done ? SproutPalette.sageDeep : .clear))
                if check.done {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 26, height: 26)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityValue(check.done ? "Done" : "Not done")
    }
}
