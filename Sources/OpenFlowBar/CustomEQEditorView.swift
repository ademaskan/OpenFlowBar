import OpenFlowCore
import SwiftUI

struct CustomEQEditorView: View {
    @ObservedObject var manager: OpenFlowManager
    @State private var isShowingSaveField = false
    @State private var newProfileName = ""

    private let trackHeight: CGFloat = 94

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(manager.customEQ.bands.enumerated()), id: \.element.id) { index, band in
                    EQBandSlider(
                        band: band,
                        trackHeight: trackHeight,
                        isCustomActive: manager.eqPreset == .custom,
                        onChange: { newDb in
                            manager.updateCustomEQBand(index: index, gainDb: newDb)
                        }
                    )
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 8) {
                Button {
                    manager.resetCustomEQ()
                } label: {
                    Label(manager.t("eq.reset"), systemImage: "arrow.uturn.backward")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if manager.eqPreset != .custom {
                    Button {
                        manager.applyCustomEQ(manager.customEQ)
                    } label: {
                        Text(manager.t("eq.enable_custom"))
                            .font(.caption2.weight(.medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                Spacer()

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isShowingSaveField.toggle()
                        if !isShowingSaveField { newProfileName = "" }
                    }
                } label: {
                    Label(manager.t("eq.save"), systemImage: "bookmark.fill")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if isShowingSaveField {
                HStack(spacing: 6) {
                    TextField(manager.t("eq.profile_placeholder"), text: $newProfileName)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .onSubmit { saveCurrentProfile() }

                    Button(manager.t("eq.add")) {
                        saveCurrentProfile()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(newProfileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            if !manager.savedEQProfiles.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(manager.t("eq.saved_profiles"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(manager.savedEQProfiles) { profile in
                                let isMatching = manager.eqPreset == .custom && profile.gainsDb == manager.customEQ.gainsDb
                                HStack(spacing: 4) {
                                    Button {
                                        manager.loadEQProfile(profile)
                                    } label: {
                                        Text(profile.name)
                                            .font(.caption2.weight(isMatching ? .semibold : .regular))
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        manager.deleteEQProfile(profile)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8, weight: .bold))
                                            .opacity(0.65)
                                    }
                                    .buttonStyle(.plain)
                                    .help(manager.t("eq.delete_profile_help"))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(isMatching ? Color.accentColor : Color.primary.opacity(0.08))
                                )
                                .foregroundStyle(isMatching ? Color.white : Color.primary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func saveCurrentProfile() {
        let trimmed = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        manager.saveEQProfile(name: trimmed)
        newProfileName = ""
        isShowingSaveField = false
    }
}

private struct EQBandSlider: View {
    let band: CustomEQBand
    let trackHeight: CGFloat
    let isCustomActive: Bool
    let onChange: (Double) -> Void

    private var normalized: CGFloat {
        let range = CustomEQBand.maxGainDb - CustomEQBand.minGainDb
        return CGFloat((band.gainDb - CustomEQBand.minGainDb) / range)
    }

    private var gainLabel: String {
        if abs(band.gainDb) < 0.05 { return "0" }
        let formatted = band.gainDb.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", band.gainDb)
            : String(format: "%.1f", band.gainDb)
        return band.gainDb > 0 ? "+\(formatted)" : formatted
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(gainLabel)
                .font(.system(size: 8.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(abs(band.gainDb) >= 0.05 ? Color.primary : Color.secondary)
                .frame(height: 11)

            GeometryReader { geo in
                let h = geo.size.height
                let midY = h / 2.0
                let thumbY = h * (1.0 - normalized)
                let fillTop = min(midY, thumbY)
                let fillHeight = max(2, abs(thumbY - midY))

                ZStack(alignment: .top) {
                    Capsule()
                        .fill(Color.primary.opacity(0.12))
                        .frame(width: 5, height: h)
                        .frame(maxWidth: .infinity)

                    Rectangle()
                        .fill(Color.secondary.opacity(0.35))
                        .frame(width: 12, height: 1)
                        .offset(y: midY - 0.5)

                    Capsule()
                        .fill(isCustomActive ? Color.accentColor : Color.secondary.opacity(0.6))
                        .frame(width: 5, height: fillHeight)
                        .offset(y: fillTop)
                        .frame(maxWidth: .infinity)

                    Circle()
                        .fill(isCustomActive ? Color.accentColor : Color.primary.opacity(0.75))
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.85), lineWidth: 1.5)
                        )
                        .frame(width: 11, height: 11)
                        .offset(y: min(max(thumbY - 5.5, 0), h - 11))
                        .frame(maxWidth: .infinity)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let clampedY = min(max(value.location.y, 0), h)
                            let fraction = 1.0 - Double(clampedY / h)
                            let db = CustomEQBand.minGainDb + fraction * (CustomEQBand.maxGainDb - CustomEQBand.minGainDb)
                            let stepped = (db * 2.0).rounded() / 2.0
                            if abs(stepped - band.gainDb) >= 0.25 {
                                onChange(stepped)
                            }
                        }
                )
            }
            .frame(height: trackHeight)

            Text(band.frequencyLabel)
                .font(.system(size: 8.5, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }
}
