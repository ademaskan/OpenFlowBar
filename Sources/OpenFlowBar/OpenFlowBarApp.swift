import AppKit
import OpenFlowCore
import SwiftUI

@main
struct OpenFlowBarApp: App {
    @StateObject private var manager = OpenFlowManager()

    init() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--render-screenshot"), args.indices.contains(idx + 1) {
            let outputPath = args[idx + 1]
            MainActor.assumeIsolated {
                ScreenshotRenderer.render(to: outputPath)
            }
            exit(0)
        }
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

@MainActor
private enum ScreenshotRenderer {
    static func render(to path: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let leftManager = OpenFlowManager(preview: true)
        leftManager.language = .english
        leftManager.listenMode = .anc
        leftManager.eqPreset = .studio

        let rightManager = OpenFlowManager(preview: true)
        rightManager.language = .english
        rightManager.listenMode = .transparency
        rightManager.eqPreset = .custom
        rightManager.customEQ.apply(gainsDb: [1.0, 0.5, -0.5, 0.0, 1.5, 2.0, 2.5, 2.0, 1.0, 0.5])

        let showcase = HStack(alignment: .top, spacing: 28) {
            popoverCard(MenuBarContentView(manager: leftManager, initialEQTab: .presets))
            popoverCard(MenuBarContentView(manager: rightManager, initialEQTab: .custom))
        }
        .padding(34)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.07, green: 0.11, blue: 0.22),
                    Color(red: 0.12, green: 0.18, blue: 0.34),
                    Color(red: 0.06, green: 0.09, blue: 0.18)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .environment(\.colorScheme, .dark)

        let hostingView = NSHostingView(rootView: showcase)
        hostingView.appearance = NSAppearance(named: .darkAqua)
        let fittingSize = hostingView.fittingSize
        let frame = NSRect(origin: .zero, size: fittingSize)
        hostingView.frame = frame

        let window = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = hostingView
        window.layoutIfNeeded()
        hostingView.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2.0
        let pixelW = Int(fittingSize.width * scale)
        let pixelH = Int(fittingSize.height * scale)
        if let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) {
            rep.size = fittingSize
            hostingView.cacheDisplay(in: frame, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? FileManager.default.createDirectory(
                    at: URL(fileURLWithPath: path).deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try? png.write(to: URL(fileURLWithPath: path))
                print("Rendered screenshot to \(path) (\(pixelW)x\(pixelH))")
            }
        }
    }

    @ViewBuilder
    private static func popoverCard<Content: View>(_ content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(red: 0.13, green: 0.14, blue: 0.17).opacity(0.96))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 22, x: 0, y: 12)
    }
}
