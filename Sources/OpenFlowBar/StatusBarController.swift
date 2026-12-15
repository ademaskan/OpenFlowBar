import AppKit
import Combine
import OpenFlowCore
import SwiftUI

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    let manager: OpenFlowManager
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let hostingController: NSHostingController<MenuBarContentView>
    private var cancellables = Set<AnyCancellable>()
    private var sizeObservation: NSKeyValueObservation?
    private var outsideClickMonitor: Any?

    init(manager: OpenFlowManager) {
        self.manager = manager
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        self.hostingController = NSHostingController(rootView: MenuBarContentView(manager: manager))
        super.init()

        hostingController.sizingOptions = [.preferredContentSize]

        popover.contentViewController = hostingController
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        sizeObservation = hostingController.observe(\.preferredContentSize, options: [.new]) { [weak self] _, change in
            guard let size = change.newValue, size.width > 100, size.height > 80 else { return }
            Task { @MainActor [weak self] in
                guard let self, self.popover.isShown else { return }
                if abs(self.popover.contentSize.height - size.height) > 1.0 ||
                   abs(self.popover.contentSize.width - size.width) > 1.0 {
                    self.popover.contentSize = size
                }
            }
        }

        configureStatusButton()
        observeMenuBarLabel()
        updateStatusButtonTitle()
    }

    deinit {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func observeMenuBarLabel() {
        Publishers.CombineLatest4(
            manager.$status,
            manager.$listenMode,
            manager.$batteryPercent,
            Publishers.CombineLatest(manager.$menuBarStyle, manager.$language)
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in
            self?.updateStatusButtonTitle()
        }
        .store(in: &cancellables)
    }

    private func updateStatusButtonTitle() {
        guard let button = statusItem.button else { return }
        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        if let img = NSImage(systemSymbolName: "headphones", accessibilityDescription: "OpenFlowBar")?
            .withSymbolConfiguration(config) {
            img.isTemplate = true
            button.image = img
        }

        if let text = compactStatusText {
            let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.attributedTitle = NSAttributedString(
                string: " \(text)",
                attributes: [.font: font]
            )
        } else {
            button.title = ""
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

    @objc private func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        manager.refreshAll()
        let fitted = hostingController.sizeThatFits(in: CGSize(width: 348, height: 1200))
        if fitted.width > 0 && fitted.height > 0 {
            popover.contentSize = fitted
        }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        startOutsideClickMonitor()
    }

    private func closePopover() {
        popover.performClose(nil)
        stopOutsideClickMonitor()
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.popover.isShown else { return }
                self.closePopover()
            }
        }
    }

    private func stopOutsideClickMonitor() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    func popoverDidClose(_ notification: Notification) {
        stopOutsideClickMonitor()
    }
}
