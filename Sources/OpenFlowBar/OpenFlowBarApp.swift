import AppKit
import OpenFlowCore
import SwiftUI

@main
struct OpenFlowBarApp: App {
    @StateObject private var manager = OpenFlowManager()

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(manager: manager)
        } label: {
            MenuBarLabelView(manager: manager)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabelView: View {
    @ObservedObject var manager: OpenFlowManager

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "headphones")
            if let text = compactStatusText {
                Text(text)
                    .monospacedDigit()
            }
        }
    }

    private var compactStatusText: String? {
        guard manager.status.isConnected else { return nil }
        switch manager.menuBarStyle {
        case .iconOnly:
            return nil
        case .iconAndBattery:
            guard let battery = manager.batteryPercent else { return nil }
            return "\(battery)%"
        case .iconModeBattery:
            var parts: [String] = []
            if let mode = manager.listenMode, mode != .off {
                parts.append(manager.t(mode.shortLocalizationKey))
            }
            if let battery = manager.batteryPercent {
                parts.append("\(battery)%")
            }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }
    }
}
