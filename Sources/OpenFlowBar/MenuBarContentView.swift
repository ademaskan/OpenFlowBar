import AppKit
import OpenFlowCore
import SwiftUI

struct MenuBarContentView: View {
    private enum EQTab: CaseIterable {
        case presets
        case custom

        var localizationKey: String {
            switch self {
            case .presets: return "eq.tab.presets"
            case .custom: return "eq.tab.custom"
            }
        }
    }

    @ObservedObject var manager: OpenFlowManager
    @State private var pendingDualDeviceTarget: Bool?
    @State private var selectedEQTab: EQTab = .presets

    private let eqColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            headerSection

            if let error = manager.lastError {
                errorBanner(error)
            }

            if manager.status.isConnected {
                Divider()
                listenModeSection
                Divider()
                eqPresetSection
                Divider()
                settingsSection
            } else {
                Divider()
                disconnectedSection
            }

            Divider()
            footerSection
        }
        .padding(14)
        .frame(width: 344)
        .onAppear {
            manager.refreshAll()
            if manager.eqPreset == .custom {
                selectedEQTab = .custom
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(manager.status.isConnected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.12))
                    .frame(width: 38, height: 38)
                Image(systemName: "headphones")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(manager.status.isConnected ? Color.accentColor : Color.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(manager.deviceName)
                    .font(.headline)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7, height: 7)
                    Text(statusSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if let battery = manager.batteryPercent {
                batteryBadge(battery)
            }

            Button {
                manager.refreshAll(force: true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .help(manager.t("action.refresh_help"))
        }
    }

    private var statusDotColor: Color {
        switch manager.status {
        case .connected: return .green
        case .connecting: return .orange
        case .disconnected: return .secondary
        }
    }

    private var statusSubtitle: String {
        if manager.status.isConnected {
            var parts = [manager.t("status.connected")]
            if let fw = manager.firmwareVersion {
                parts.append("v\(fw)")
            }
            if let profile = manager.audioProfile.badgeText(language: manager.language) {
                parts.append(profile)
            }
            return parts.joined(separator: " · ")
        }
        return manager.status.label(language: manager.language)
    }

    private func batteryBadge(_ percent: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: batterySymbol(for: percent))
                .foregroundStyle(batteryColor(for: percent))
            Text("\(percent)%")
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.primary.opacity(0.06), in: Capsule())
    }

    private func batterySymbol(for percent: Int) -> String {
        switch percent {
        case 88...100: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    private func batteryColor(for percent: Int) -> Color {
        if percent <= 15 { return .red }
        if percent <= 30 { return .orange }
        return .green
    }

    // MARK: - Listen Mode

    private var listenModeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(manager.t("section.listen_mode"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if manager.audioProfile.isHFPMode {
                hfpNoticeBanner
            }

            HStack(spacing: 6) {
                ForEach(ListenMode.allCases) { mode in
                    let isSelected = manager.listenMode == mode
                    Button {
                        manager.setListenMode(mode)
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: mode.symbolName)
                                .font(.system(size: 16, weight: .medium))
                            Text(manager.t(mode.localizationKey))
                                .font(.caption.weight(isSelected ? .semibold : .regular))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isSelected ? modeAccentColor(mode) : Color.primary.opacity(0.06))
                        )
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func modeAccentColor(_ mode: ListenMode) -> Color {
        switch mode {
        case .anc: return .accentColor
        case .transparency: return .teal
        case .off: return Color(nsColor: .darkGray)
        }
    }

    private var hfpNoticeBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "mic.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                Text(manager.t("audio.hfp_title"))
                    .font(.caption.weight(.semibold))
            }
            Text(manager.t("audio.hfp_description"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                manager.switchToBuiltInMicrophone()
            } label: {
                Label(manager.t("audio.switch_builtin_mic"), systemImage: "laptopcomputer")
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(9)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    // MARK: - Equalizer

    private var eqPresetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(manager.t("section.equalizer"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let active = manager.eqPreset {
                    Text(active == .custom ? manager.t("eq.preset.custom") : active.title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }

            Picker("", selection: $selectedEQTab) {
                ForEach(EQTab.allCases, id: \.self) { tab in
                    Text(manager.t(tab.localizationKey)).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)

            if selectedEQTab == .presets {
                LazyVGrid(columns: eqColumns, spacing: 6) {
                    ForEach(EQPreset.selectablePresets) { preset in
                        let isSelected = manager.eqPreset == preset
                        Button {
                            manager.setEQPreset(preset)
                        } label: {
                            Text(preset.title)
                                .font(.caption2.weight(isSelected ? .semibold : .regular))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .padding(.horizontal, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                                )
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                CustomEQEditorView(manager: manager)
            }
        }
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(manager.t("settings.dual_device"))
                        .font(.callout)
                    Text(manager.t("settings.dual_device_subtitle"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { manager.dualDeviceEnabled ?? false },
                    set: { newValue in
                        if newValue != (manager.dualDeviceEnabled ?? false) {
                            pendingDualDeviceTarget = newValue
                        }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(manager.dualDeviceEnabled == nil)
            }

            if let target = pendingDualDeviceTarget {
                HStack(spacing: 8) {
                    Text(manager.t("settings.dual_device_restart_warning"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                    Spacer()
                    Button(manager.t("settings.cancel")) {
                        pendingDualDeviceTarget = nil
                    }
                    .buttonStyle(.borderless)
                    .font(.caption2)

                    Button(manager.t(target ? "settings.turn_on" : "settings.turn_off")) {
                        pendingDualDeviceTarget = nil
                        manager.setDualDevice(target)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
                .padding(8)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            }

            HStack {
                Text(manager.t("settings.menubar_style"))
                    .font(.callout)
                Spacer()
                Picker("", selection: $manager.menuBarStyle) {
                    ForEach(MenuBarDisplayStyle.allCases) { style in
                        Text(manager.t(style.localizationKey)).tag(style)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(width: 158)
            }

            languagePickerRow
            launchAtLoginRow
        }
    }

    private var languagePickerRow: some View {
        HStack {
            Text(manager.t("settings.language"))
                .font(.callout)
            Spacer()
            Picker("", selection: $manager.language) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang == .system ? manager.t("settings.language.system") : lang.nativeName)
                        .tag(lang)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .frame(width: 158)
        }
    }

    private var launchAtLoginRow: some View {
        HStack {
            Text(manager.t("settings.launch_at_login"))
                .font(.callout)
            Spacer()
            Toggle("", isOn: Binding(
                get: { manager.launchAtLogin },
                set: { manager.setLaunchAtLogin($0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
    }

    // MARK: - Disconnected State

    private var disconnectedSection: some View {
        VStack(spacing: 10) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)

            Text(manager.status.label(language: manager.language))
                .font(.callout.weight(.medium))

            Text(manager.t("disconnected.hint"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                manager.connectIfAvailable(force: true)
            } label: {
                Label(manager.t("action.reconnect"), systemImage: "arrow.triangle.2.circlepath")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .disabled(manager.isBusy)

            VStack(spacing: 8) {
                languagePickerRow
                launchAtLoginRow
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 6)
    }

    // MARK: - Error & Footer

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.caption)
            Text(message)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                manager.lastError = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
            }
            .buttonStyle(.borderless)
        }
        .padding(8)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }

    private var footerSection: some View {
        VStack(spacing: 6) {
            HStack {
                if manager.status.isConnected {
                    Button(manager.t("action.pause_channel")) {
                        manager.disconnectManually()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(manager.t("action.pause_channel_help"))
                } else {
                    Button(manager.t("action.bluetooth_settings")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button(manager.t("action.quit")) {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Text(manager.t("disclaimer.unofficial"))
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}
