import Foundation
import IOBluetooth
import OpenFlowCore
import ServiceManagement

enum ConnectionStatus: Equatable {
    case disconnected(String)
    case connecting
    case connected

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    func label(language: AppLanguage) -> String {
        switch self {
        case .disconnected(let key): return L10n.string(key, language: language)
        case .connecting: return L10n.string("status.connecting", language: language)
        case .connected: return L10n.string("status.connected", language: language)
        }
    }
}

@MainActor
final class OpenFlowManager: NSObject, ObservableObject {
    @Published var status: ConnectionStatus = .disconnected("status.waiting")
    @Published var deviceName: String = "OpenFlowBar"
    @Published var modelProfile: DeviceModelProfile = DeviceCatalog.sonoFlow
    @Published var batteryPercent: Int?
    @Published var firmwareVersion: String?
    @Published var listenMode: ListenMode?
    @Published var ancStrength: ANCStrength = .strong
    @Published var eqPreset: EQPreset?
    @Published var dualDeviceEnabled: Bool?
    @Published var connectionMode: ConnectionMode?
    @Published var spatialAudioEnabled: Bool?
    @Published var lastUpdated: Date?
    @Published var isBusy: Bool = false
    @Published var lastError: String?
    @Published var launchAtLogin: Bool = false
    @Published var audioProfile = AudioProfileState()
    @Published var outputVolume: Double = 0.5
    @Published var customEQ: CustomEQCurve = .defaultTenBand
    @Published var savedEQProfiles: [SavedEQProfile] = []
    @Published var updateState: UpdateCheckState = .idle

    @Published var menuBarStyle: MenuBarDisplayStyle = .iconModeBattery {
        didSet {
            UserDefaults.standard.set(menuBarStyle.rawValue, forKey: Self.menuBarStyleKey)
        }
    }
    @Published var language: AppLanguage = .system {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageKey)
        }
    }
    @Published var globalHotKeyEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(globalHotKeyEnabled, forKey: Self.hotKeyEnabledKey)
            syncHotKeyRegistration()
        }
    }
    @Published var notificationsEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(notificationsEnabled, forKey: Self.notificationsEnabledKey)
            if notificationsEnabled {
                notificationManager.requestAuthorizationIfNeeded()
            }
        }
    }

    private static let savedProfilesKey = "OpenFlowBar.savedEQProfiles"
    private static let menuBarStyleKey = "OpenFlowBar.menuBarStyle"
    private static let languageKey = "OpenFlowBar.language"
    private static let hotKeyEnabledKey = "OpenFlowBar.hotKeyEnabled"
    private static let notificationsEnabledKey = "OpenFlowBar.notificationsEnabled"

    private let audioMonitor = AudioProfileMonitor()
    private let hotKeyManager = GlobalHotKeyManager()
    private let notificationManager = NotificationManager()
    private let updateChecker = UpdateChecker()

    private let isPreviewMode: Bool
    private var bluetoothDevice: IOBluetoothDevice?
    private var rfcommChannel: IOBluetoothRFCOMMChannel?
    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotification: IOBluetoothUserNotification?
    private var pollTimer: Timer?
    private var customEQWriteWorkItem: DispatchWorkItem?
    private var frameBuilder = HeadphoneFrameBuilder(headSecondByte: 0x01)
    private var frameParser = HeadphoneFrameParser()
    private var userManuallyDisconnected = false
    private var lastRefreshTime: Date = .distantPast
    private var lastAppInitiatedModeChange: Date = .distantPast
    private var cachedSPPChannelID: BluetoothRFCOMMChannelID?

    var appVersion: String {
        updateChecker.currentVersionString
    }

    override init() {
        self.isPreviewMode = false
        super.init()
        loadPreferences()
        refreshLaunchAtLoginState()
        refreshAudioProfile()
        syncHotKeyRegistration()
        setupNotifications()
        startPollingTimer()
        connectIfAvailable()
    }

    /// Preview / screenshot-only initializer that does not touch Bluetooth or system audio.
    init(preview: Bool) {
        self.isPreviewMode = preview
        super.init()
        if preview {
            self.status = .connected
            self.deviceName = "1MORE SonoFlow"
            self.modelProfile = DeviceCatalog.sonoFlow
            self.batteryPercent = 88
            self.firmwareVersion = "1.3.0"
            self.listenMode = .anc
            self.eqPreset = .studio
            self.dualDeviceEnabled = true
            self.outputVolume = 0.72
            self.audioProfile = AudioProfileState(
                isHFPMode: false,
                isHeadphoneDefaultInput: false,
                isHeadphoneDefaultOutput: true,
                sampleRateHz: 48000,
                outputChannels: 2,
                defaultInputName: "MacBook Pro Microphone",
                defaultOutputName: "1MORE SonoFlow",
                outputVolume: 0.72,
                activeMicApps: []
            )
            self.savedEQProfiles = [
                SavedEQProfile(name: "Gaming", gainsDb: [0.5, 0, -0.5, 0.5, 1.5, 2.0, 2.5, 2.0, 1.0, 0.5]),
                SavedEQProfile(name: "Movies", gainsDb: [2.0, 1.5, 0.5, 0, 0.5, 1.0, 0.5, 1.0, 1.5, 1.0])
            ]
        }
    }

    deinit {
        pollTimer?.invalidate()
        connectNotification?.unregister()
        disconnectNotification?.unregister()
        hotKeyManager.unregister()
        rfcommChannel?.close()
    }

    func t(_ key: String) -> String {
        L10n.string(key, language: language)
    }

    // MARK: - Public Controls

    func connectIfAvailable(force: Bool = false) {
        guard !isPreviewMode else { return }
        if force {
            userManuallyDisconnected = false
            lastError = nil
        }
        guard !userManuallyDisconnected else { return }
        if rfcommChannel?.isOpen() == true {
            status = .connected
            return
        }

        guard let device = findSupportedDevice() else {
            bluetoothDevice = nil
            clearDeviceReadings()
            status = .disconnected("status.not_paired")
            return
        }

        let name = device.name ?? "OpenFlowBar"
        deviceName = name
        let matched = DeviceCatalog.match(deviceName: name)
        if matched.id != modelProfile.id {
            modelProfile = matched
            customEQ = matched.defaultCustomEQ
        }
        bluetoothDevice = device

        guard device.isConnected() else {
            clearDeviceReadings()
            status = .disconnected("status.bluetooth_off")
            return
        }

        registerDisconnectNotification(for: device)
        openSPPChannel(on: device)
    }

    func disconnectManually() {
        userManuallyDisconnected = true
        closeChannel()
        status = .disconnected("status.paused")
    }

    func refreshAudioProfile() {
        let hint = bluetoothDevice?.name ?? "SonoFlow"
        audioProfile = audioMonitor.inspect(deviceNameHint: hint)
        if let vol = audioProfile.outputVolume {
            outputVolume = Double(vol)
        }
    }

    func setOutputVolume(_ value: Double) {
        let clamped = min(max(value, 0.0), 1.0)
        outputVolume = clamped
        audioMonitor.setCurrentOutputVolume(Float(clamped))
    }

    func toggleAudioOutput() {
        let hint = bluetoothDevice?.name ?? "SonoFlow"
        if audioProfile.isHeadphoneDefaultOutput {
            _ = audioMonitor.switchOutputToBuiltInSpeakers()
        } else {
            _ = audioMonitor.switchOutputToHeadphones(deviceNameHint: hint)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refreshAudioProfile()
        }
    }

    func switchToBuiltInMicrophone() {
        lastError = nil
        if audioMonitor.switchInputToBuiltInMicrophone() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.refreshAudioProfile()
                self?.refreshAll(force: true)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
                self?.refreshAudioProfile()
            }
        } else {
            lastError = t("error.no_builtin_mic")
        }
    }

    func refreshAll(force: Bool = false) {
        guard !isPreviewMode else { return }
        refreshAudioProfile()
        guard rfcommChannel?.isOpen() == true else {
            connectIfAvailable(force: force)
            return
        }
        if !force && Date().timeIntervalSince(lastRefreshTime) < 1.5 {
            return
        }
        lastRefreshTime = Date()
        sendSequenced(buildInitialReadQueue(includeHandshake: false))
    }

    func cycleListenMode(viaHotKey: Bool = false) {
        guard rfcommChannel?.isOpen() == true else {
            connectIfAvailable(force: true)
            return
        }
        let next = (listenMode ?? .off).nextCycled
        setListenMode(next, notify: viaHotKey)
    }

    func setListenMode(_ mode: ListenMode, notify: Bool = false) {
        guard rfcommChannel?.isOpen() == true else {
            connectIfAvailable(force: true)
            return
        }
        let previous = listenMode
        lastAppInitiatedModeChange = Date()
        listenMode = mode
        lastError = nil

        let wireByte: UInt8 = (mode == .anc) ? ancStrength.rawValue : mode.rawValue
        sendFrame(command: .setListenMode, payload: [wireByte])

        if notify {
            notificationManager.notifyModeChanged(
                deviceName: deviceName,
                modeTitle: t(mode.localizationKey),
                enabled: notificationsEnabled,
                language: language
            )
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.rfcommChannel?.isOpen() == true else { return }
            self.sendFrame(command: .getListenMode)
            if self.listenMode == nil {
                self.listenMode = previous
            }
        }
    }

    func setANCStrength(_ strength: ANCStrength) {
        guard rfcommChannel?.isOpen() == true else {
            connectIfAvailable(force: true)
            return
        }
        ancStrength = strength
        listenMode = .anc
        lastAppInitiatedModeChange = Date()
        lastError = nil
        sendFrame(command: .setListenMode, payload: [strength.rawValue])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.rfcommChannel?.isOpen() == true else { return }
            self.sendFrame(command: .getListenMode)
        }
    }

    func setGameMode(_ enabled: Bool) {
        guard modelProfile.supportsGameMode, rfcommChannel?.isOpen() == true else { return }
        let target: ConnectionMode = enabled ? .game : .standard
        connectionMode = target
        lastError = nil
        sendFrame(command: .setConnectionMode, payload: [target.rawValue])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.rfcommChannel?.isOpen() == true else { return }
            self.sendFrame(command: .getConnectionMode)
        }
    }

    func setSpatialAudio(_ enabled: Bool) {
        guard modelProfile.supportsSpatialAudio, rfcommChannel?.isOpen() == true else { return }
        spatialAudioEnabled = enabled
        lastError = nil
        sendFrame(command: .setSpatialAudio, payload: [enabled ? 0x01 : 0x00])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.rfcommChannel?.isOpen() == true else { return }
            self.sendFrame(command: .getSpatialAudio)
        }
    }

    func setEQPreset(_ preset: EQPreset) {
        guard rfcommChannel?.isOpen() == true else {
            connectIfAvailable(force: true)
            return
        }
        eqPreset = preset
        lastError = nil
        sendFrame(command: .setEQPreset, payload: [preset.rawValue])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.rfcommChannel?.isOpen() == true else { return }
            self.sendFrame(command: .getEQPreset)
        }
    }

    func updateCustomEQBand(index: Int, gainDb: Double) {
        guard customEQ.bands.indices.contains(index) else { return }
        let stepped = (gainDb * 2.0).rounded() / 2.0
        customEQ.bands[index].gainDb = min(max(stepped, CustomEQBand.minGainDb), CustomEQBand.maxGainDb)
        scheduleCustomEQWrite(delay: 0.16)
    }

    func applyCustomEQ(_ curve: CustomEQCurve) {
        customEQ = curve
        scheduleCustomEQWrite(delay: 0.0)
    }

    func resetCustomEQ() {
        var flat = customEQ
        flat.resetFlat()
        applyCustomEQ(flat)
    }

    func saveEQProfile(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let existingIdx = savedEQProfiles.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            savedEQProfiles[existingIdx].gainsDb = customEQ.gainsDb
        } else {
            savedEQProfiles.append(SavedEQProfile(name: trimmed, gainsDb: customEQ.gainsDb))
        }
        persistSavedEQProfiles()
    }

    func loadEQProfile(_ profile: SavedEQProfile) {
        var curve = customEQ
        curve.apply(gainsDb: profile.gainsDb)
        applyCustomEQ(curve)
    }

    func deleteEQProfile(_ profile: SavedEQProfile) {
        savedEQProfiles.removeAll { $0.id == profile.id }
        persistSavedEQProfiles()
    }

    func setDualDevice(_ enabled: Bool) {
        guard rfcommChannel?.isOpen() == true else {
            connectIfAvailable(force: true)
            return
        }
        dualDeviceEnabled = enabled
        lastError = nil
        sendFrame(command: .setDualDevice, payload: [enabled ? 0x01 : 0x00])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, self.rfcommChannel?.isOpen() == true else { return }
            self.sendFrame(command: .getDualDevice)
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginState()
        } catch {
            lastError = L10n.format("error.launch_login_failed", language: language, error.localizedDescription)
            refreshLaunchAtLoginState()
        }
    }

    func checkForUpdates() {
        guard updateState != .checking else { return }
        updateState = .checking
        Task {
            let result = await updateChecker.checkForUpdate()
            self.updateState = result
        }
    }

    // MARK: - Private Setup & Preferences

    private func buildInitialReadQueue(includeHandshake: Bool) -> [(HeadphoneCommand, [UInt8])] {
        var queue: [(HeadphoneCommand, [UInt8])] = []
        if includeHandshake {
            queue.append((.handshake, [0x01]))
        }
        queue.append((.batteryAndVersion, []))
        queue.append((.getListenMode, []))
        queue.append((.getEQPreset, []))
        if modelProfile.supportsDualDevice {
            queue.append((.getDualDevice, []))
        }
        if modelProfile.supportsGameMode {
            queue.append((.getConnectionMode, []))
        }
        if modelProfile.supportsSpatialAudio {
            queue.append((.getSpatialAudio, []))
        }
        if modelProfile.supportsCustomEQ {
            queue.append((.getEQParameters, customEQ.encodeReadPayload()))
        }
        return queue
    }

    private func syncHotKeyRegistration() {
        if globalHotKeyEnabled {
            hotKeyManager.register { [weak self] in
                Task { @MainActor [weak self] in
                    self?.cycleListenMode(viaHotKey: true)
                }
            }
        } else {
            hotKeyManager.unregister()
        }
    }

    private func scheduleCustomEQWrite(delay: TimeInterval) {
        customEQWriteWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.rfcommChannel?.isOpen() == true else { return }
            self.lastError = nil
            let needsCustomSelect = (self.eqPreset != .custom)
            self.eqPreset = .custom
            let eqPayload = self.customEQ.encodeWritePayload()
            if needsCustomSelect {
                self.sendSequenced([
                    (.setEQPreset, [EQPreset.custom.rawValue]),
                    (.setEQParameters, eqPayload)
                ])
            } else {
                self.sendFrame(command: .setEQParameters, payload: eqPayload)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, self.rfcommChannel?.isOpen() == true else { return }
                self.sendFrame(command: .getEQPreset)
            }
        }
        customEQWriteWorkItem = item
        if delay <= 0 {
            item.perform()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func loadPreferences() {
        if let rawStyle = UserDefaults.standard.string(forKey: Self.menuBarStyleKey),
           let style = MenuBarDisplayStyle(rawValue: rawStyle) {
            menuBarStyle = style
        }
        if let rawLang = UserDefaults.standard.string(forKey: Self.languageKey),
           let lang = AppLanguage(rawValue: rawLang) {
            language = lang
        }
        if UserDefaults.standard.object(forKey: Self.hotKeyEnabledKey) != nil {
            globalHotKeyEnabled = UserDefaults.standard.bool(forKey: Self.hotKeyEnabledKey)
        }
        if UserDefaults.standard.object(forKey: Self.notificationsEnabledKey) != nil {
            notificationsEnabled = UserDefaults.standard.bool(forKey: Self.notificationsEnabledKey)
        }
        if let data = UserDefaults.standard.data(forKey: Self.savedProfilesKey),
           let profiles = try? JSONDecoder().decode([SavedEQProfile].self, from: data) {
            savedEQProfiles = profiles
        }
    }

    private func persistSavedEQProfiles() {
        if let data = try? JSONEncoder().encode(savedEQProfiles) {
            UserDefaults.standard.set(data, forKey: Self.savedProfilesKey)
        }
    }

    private func refreshLaunchAtLoginState() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    private func setupNotifications() {
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(handleDeviceConnected(_:device:))
        )
    }

    private func registerDisconnectNotification(for device: IOBluetoothDevice) {
        disconnectNotification?.unregister()
        disconnectNotification = device.register(
            forDisconnectNotification: self,
            selector: #selector(handleDeviceDisconnected(_:device:))
        )
    }

    @objc private func handleDeviceConnected(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        guard let device, isSupportedDevice(device) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.connectIfAvailable()
        }
    }

    @objc private func handleDeviceDisconnected(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        guard let device, device.addressString == bluetoothDevice?.addressString else { return }
        closeChannel()
        clearDeviceReadings()
        status = .disconnected("status.bluetooth_disconnected")
    }

    private func startPollingTimer() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 20.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.refreshAudioProfile()
                if self.rfcommChannel?.isOpen() == true {
                    self.sendSequenced([
                        (.batteryAndVersion, []),
                        (.getListenMode, [])
                    ])
                } else if !self.userManuallyDisconnected {
                    self.connectIfAvailable()
                }
            }
        }
    }

    private func isSupportedDevice(_ device: IOBluetoothDevice) -> Bool {
        let name = (device.name ?? "").lowercased()
        return name.contains("sonoflow") || name.contains("1more")
    }

    private func findSupportedDevice() -> IOBluetoothDevice? {
        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return nil
        }
        let sonoFlows = paired.filter { ($0.name ?? "").localizedCaseInsensitiveContains("SonoFlow") }
        if let connectedSonoFlow = sonoFlows.first(where: { $0.isConnected() }) {
            return connectedSonoFlow
        }
        if let anySonoFlow = sonoFlows.first {
            return anySonoFlow
        }
        let compatible = paired.filter { ($0.name ?? "").localizedCaseInsensitiveContains("1MORE") }
        return compatible.first(where: { $0.isConnected() }) ?? compatible.first
    }

    private func resolveSPPChannelID(on device: IOBluetoothDevice) -> BluetoothRFCOMMChannelID? {
        if let cached = cachedSPPChannelID, cached != 0 {
            return cached
        }
        if let found = extractSPPChannelID(from: device) {
            cachedSPPChannelID = found
            return found
        }
        _ = device.performSDPQuery(nil)
        if let found = extractSPPChannelID(from: device) {
            cachedSPPChannelID = found
            return found
        }
        return nil
    }

    private func extractSPPChannelID(from device: IOBluetoothDevice) -> BluetoothRFCOMMChannelID? {
        guard let services = device.services as? [IOBluetoothSDPServiceRecord] else {
            return nil
        }
        let sppUUID = IOBluetoothSDPUUID(uuid16: 0x1101)

        for svc in services {
            var chID: BluetoothRFCOMMChannelID = 0
            guard svc.getRFCOMMChannelID(&chID) == kIOReturnSuccess, chID != 0 else { continue }
            let name = (svc.getServiceName() ?? "").lowercased()
            if name.contains("ota") { continue }
            if let classList = svc.attributes?[1] {
                let desc = "\(classList)".lowercased()
                if desc.contains("11 01") || desc.contains("1101") {
                    return chID
                }
            }
        }

        for svc in services {
            var chID: BluetoothRFCOMMChannelID = 0
            guard svc.getRFCOMMChannelID(&chID) == kIOReturnSuccess, chID != 0 else { continue }
            let name = (svc.getServiceName() ?? "").lowercased()
            if name.contains("spp") && !name.contains("ota") {
                return chID
            }
        }

        if let sppUUID {
            for svc in services {
                var chID: BluetoothRFCOMMChannelID = 0
                guard svc.getRFCOMMChannelID(&chID) == kIOReturnSuccess, chID != 0 else { continue }
                let name = (svc.getServiceName() ?? "").lowercased()
                if !name.contains("ota") && svc.hasService(from: [sppUUID]) {
                    return chID
                }
            }
        }

        return nil
    }

    private func openSPPChannel(on device: IOBluetoothDevice) {
        guard status != .connecting else { return }
        status = .connecting
        isBusy = true
        lastError = nil

        guard let channelID = resolveSPPChannelID(on: device) else {
            isBusy = false
            status = .disconnected("status.spp_not_found")
            lastError = t("error.spp_missing")
            return
        }

        var channel: IOBluetoothRFCOMMChannel?
        let result = device.openRFCOMMChannelAsync(&channel, withChannelID: channelID, delegate: self)
        if result != kIOReturnSuccess {
            isBusy = false
            cachedSPPChannelID = nil
            status = .disconnected("status.channel_failed")
            lastError = t("error.channel_busy")
            return
        }
        self.rfcommChannel = channel
    }

    private func closeChannel() {
        rfcommChannel?.setDelegate(nil)
        rfcommChannel?.close()
        rfcommChannel = nil
        frameParser.reset()
        isBusy = false
    }

    private func clearDeviceReadings() {
        batteryPercent = nil
        firmwareVersion = nil
        listenMode = nil
        eqPreset = nil
        dualDeviceEnabled = nil
        connectionMode = nil
        spatialAudioEnabled = nil
    }

    // MARK: - Frame I/O

    private func sendSequenced(_ commands: [(HeadphoneCommand, [UInt8])]) {
        for (index, item) in commands.enumerated() {
            let delay = Double(index) * 0.12
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.rfcommChannel?.isOpen() == true else { return }
                self.sendFrame(command: item.0, payload: item.1)
            }
        }
    }

    private func sendFrame(command: HeadphoneCommand, payload: [UInt8] = []) {
        guard let channel = rfcommChannel, channel.isOpen() else { return }
        var bytes = frameBuilder.build(command: command, payload: payload)
        let res = channel.writeSync(&bytes, length: UInt16(bytes.count))
        if res != kIOReturnSuccess {
            lastError = L10n.format("error.send_failed", language: language, res)
        }
    }

    private func handleIncomingFrame(_ frame: HeadphoneFrame) {
        guard let command = frame.command else { return }
        lastUpdated = Date()

        switch command {
        case .handshake:
            break

        case .batteryAndVersion:
            if let info = DeviceBatteryInfo.parse(payload: frame.payload) {
                batteryPercent = info.batteryPercent
                firmwareVersion = info.firmwareVersion
                notificationManager.checkBattery(
                    info.batteryPercent,
                    deviceName: deviceName,
                    enabled: notificationsEnabled,
                    language: language
                )
            }

        case .getListenMode:
            if let first = frame.payload.first, let mode = ListenMode(protocolByte: first) {
                let previousMode = listenMode
                if let strength = ANCStrength(rawValue: first) {
                    ancStrength = strength
                }
                listenMode = mode
                if let previousMode, previousMode != mode,
                   Date().timeIntervalSince(lastAppInitiatedModeChange) > 2.5 {
                    notificationManager.notifyModeChanged(
                        deviceName: deviceName,
                        modeTitle: t(mode.localizationKey),
                        enabled: notificationsEnabled,
                        language: language
                    )
                }
            }

        case .setListenMode:
            if let ack = frame.payload.first, ack == 0x00 {
                refreshAudioProfile()
                if audioProfile.isHFPMode {
                    lastError = t("error.listen_mode_hfp")
                } else {
                    lastError = t("error.listen_mode_rejected")
                }
                sendFrame(command: .getListenMode)
            }

        case .getEQPreset:
            if let first = frame.payload.first, let preset = EQPreset(rawValue: first) {
                eqPreset = preset
            }

        case .setEQPreset:
            if let ack = frame.payload.first, ack == 0x00 {
                lastError = t("error.eq_preset_failed")
                sendFrame(command: .getEQPreset)
            }

        case .getEQParameters:
            if let parsed = CustomEQCurve.parse(payload: frame.payload, zeroRawGain: modelProfile.eqZeroRawGain) {
                customEQ = parsed
            }

        case .setEQParameters:
            if let ack = frame.payload.first, ack == 0x00 {
                lastError = t("error.custom_eq_failed")
                sendFrame(command: .getEQParameters, payload: customEQ.encodeReadPayload())
            }

        case .getDualDevice:
            if let first = frame.payload.first {
                dualDeviceEnabled = (first == 0x01)
            }

        case .setDualDevice:
            if let ack = frame.payload.first, ack == 0x00 {
                lastError = t("error.dual_device_failed")
                sendFrame(command: .getDualDevice)
            }

        case .getConnectionMode:
            if let first = frame.payload.first, let mode = ConnectionMode(rawValue: first) {
                connectionMode = mode
            }

        case .setConnectionMode:
            if let ack = frame.payload.first, ack == 0x00 {
                lastError = t("error.game_mode_failed")
                sendFrame(command: .getConnectionMode)
            }

        case .getSpatialAudio:
            if let first = frame.payload.first {
                spatialAudioEnabled = (first == 0x01)
            }

        case .setSpatialAudio:
            if let ack = frame.payload.first, ack == 0x00 {
                lastError = t("error.spatial_audio_failed")
                sendFrame(command: .getSpatialAudio)
            }
        }
    }
}

extension OpenFlowManager: IOBluetoothRFCOMMChannelDelegate {
    nonisolated func rfcommChannelOpenComplete(_ rfcommChannel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isBusy = false
            if error == kIOReturnSuccess {
                self.rfcommChannel = rfcommChannel
                self.frameParser.reset()
                self.status = .connected
                self.lastError = nil
                self.sendSequenced(self.buildInitialReadQueue(includeHandshake: true))
            } else {
                self.rfcommChannel = nil
                self.cachedSPPChannelID = nil
                self.status = .disconnected("status.connection_failed")
                self.lastError = L10n.format("error.spp_open_failed", language: self.language, error)
            }
        }
    }

    nonisolated func rfcommChannelData(_ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int) {
        guard dataLength > 0, let dataPointer else { return }
        let bytes = Array(UnsafeBufferPointer(
            start: dataPointer.assumingMemoryBound(to: UInt8.self),
            count: dataLength
        ))
        Task { @MainActor [weak self] in
            guard let self else { return }
            let frames = self.frameParser.append(bytes)
            for frame in frames {
                self.handleIncomingFrame(frame)
            }
        }
    }

    nonisolated func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.rfcommChannel = nil
            self.frameParser.reset()
            self.isBusy = false
            if !self.userManuallyDisconnected {
                self.status = .disconnected("status.channel_closed")
            }
        }
    }
}
