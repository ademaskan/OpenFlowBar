import AppKit
import AudioToolbox
import CoreAudio
import Foundation

struct AudioProfileState: Equatable {
    var isHFPMode: Bool = false
    var isHeadphoneDefaultInput: Bool = false
    var isHeadphoneDefaultOutput: Bool = false
    var sampleRateHz: Double?
    var outputChannels: Int?
    var defaultInputName: String?
    var defaultOutputName: String?
    var outputVolume: Float?
    var activeMicApps: [String] = []

    func badgeText(language: AppLanguage) -> String? {
        if isHFPMode {
            return L10n.string("audio.hfp_badge", language: language)
        }
        if let sr = sampleRateHz, sr > 0 {
            let khz = sr / 1000.0
            let formatted = khz.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0fk", khz)
                : String(format: "%.1fk", khz)
            return "A2DP \(formatted)"
        }
        return nil
    }
}

final class AudioProfileMonitor {
    func inspect(deviceNameHint: String) -> AudioProfileState {
        var state = AudioProfileState()
        let devices = allAudioDeviceIDs()

        if let defaultInput = defaultDeviceID(selector: kAudioHardwarePropertyDefaultInputDevice) {
            let inputName = deviceName(for: defaultInput)
            state.defaultInputName = inputName
            if let inputName, inputName.localizedCaseInsensitiveContains(deviceNameHint) {
                state.isHeadphoneDefaultInput = true
            }
        }

        let defaultOutput = defaultDeviceID(selector: kAudioHardwarePropertyDefaultOutputDevice)
        if let defaultOutput {
            let outputName = deviceName(for: defaultOutput)
            state.defaultOutputName = outputName
            if let outputName, outputName.localizedCaseInsensitiveContains(deviceNameHint) {
                state.isHeadphoneDefaultOutput = true
            }
            state.outputVolume = readVolume(for: defaultOutput)
        }

        for id in devices {
            guard let name = deviceName(for: id),
                  name.localizedCaseInsensitiveContains(deviceNameHint) else {
                continue
            }
            let outChannels = channelCount(for: id, scope: kAudioDevicePropertyScopeOutput)
            if outChannels > 0 {
                let sampleRate = nominalSampleRate(for: id)
                state.outputChannels = outChannels
                state.sampleRateHz = sampleRate
                if outChannels == 1 || (sampleRate ?? 48000) <= 24000 {
                    state.isHFPMode = true
                }
                if state.isHeadphoneDefaultOutput {
                    state.outputVolume = readVolume(for: id) ?? state.outputVolume
                }
                break
            }
        }

        if state.isHFPMode {
            state.activeMicApps = detectActiveMicAppNames()
        }

        return state
    }

    @discardableResult
    func setCurrentOutputVolume(_ volume: Float) -> Bool {
        guard let outputID = defaultDeviceID(selector: kAudioHardwarePropertyDefaultOutputDevice) else {
            return false
        }
        return writeVolume(volume, for: outputID)
    }

    @discardableResult
    func switchOutputToHeadphones(deviceNameHint: String) -> Bool {
        for id in allAudioDeviceIDs() {
            guard channelCount(for: id, scope: kAudioDevicePropertyScopeOutput) > 0,
                  let name = deviceName(for: id),
                  name.localizedCaseInsensitiveContains(deviceNameHint) else {
                continue
            }
            return setDefaultDevice(id, selector: kAudioHardwarePropertyDefaultOutputDevice)
        }
        return false
    }

    @discardableResult
    func switchOutputToBuiltInSpeakers() -> Bool {
        let devices = allAudioDeviceIDs()
        for id in devices {
            guard channelCount(for: id, scope: kAudioDevicePropertyScopeOutput) > 0 else { continue }
            if transportType(for: id) == kAudioDeviceTransportTypeBuiltIn {
                return setDefaultDevice(id, selector: kAudioHardwarePropertyDefaultOutputDevice)
            }
        }
        for id in devices {
            guard channelCount(for: id, scope: kAudioDevicePropertyScopeOutput) > 0 else { continue }
            let t = transportType(for: id)
            if t != kAudioDeviceTransportTypeBluetooth && t != kAudioDeviceTransportTypeBluetoothLE {
                return setDefaultDevice(id, selector: kAudioHardwarePropertyDefaultOutputDevice)
            }
        }
        return false
    }

    @discardableResult
    func switchInputToBuiltInMicrophone() -> Bool {
        let devices = allAudioDeviceIDs()

        var targetID: AudioDeviceID?
        for id in devices {
            guard channelCount(for: id, scope: kAudioDevicePropertyScopeInput) > 0 else { continue }
            if transportType(for: id) == kAudioDeviceTransportTypeBuiltIn {
                targetID = id
                break
            }
        }

        if targetID == nil {
            for id in devices {
                guard channelCount(for: id, scope: kAudioDevicePropertyScopeInput) > 0 else { continue }
                let transport = transportType(for: id)
                if transport != kAudioDeviceTransportTypeBluetooth &&
                   transport != kAudioDeviceTransportTypeBluetoothLE {
                    targetID = id
                    break
                }
            }
        }

        guard let newInput = targetID else { return false }
        return setDefaultDevice(newInput, selector: kAudioHardwarePropertyDefaultInputDevice)
    }

    // MARK: - Active Mic App Detection

    private func detectActiveMicAppNames() -> [String] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
              size > 0 else {
            return []
        }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var processObjects = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &processObjects) == noErr else {
            return []
        }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        var names: [String] = []
        var seen = Set<String>()

        for procObj in processObjects {
            var isInputRunning: UInt32 = 0
            var u32Size = UInt32(MemoryLayout<UInt32>.size)
            var inAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningInput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectGetPropertyData(procObj, &inAddr, 0, nil, &u32Size, &isInputRunning) == noErr,
                  isInputRunning != 0 else {
                continue
            }

            var pid: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            var pidAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyPID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectGetPropertyData(procObj, &pidAddr, 0, nil, &pidSize, &pid)
            if pid == ownPID { continue }

            var bundleCF: Unmanaged<CFString>?
            var bundleSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var bundleAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyBundleID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var bundleID = ""
            if AudioObjectGetPropertyData(procObj, &bundleAddr, 0, nil, &bundleSize, &bundleCF) == noErr,
               let cfStr = bundleCF?.takeUnretainedValue() {
                bundleID = cfStr as String
            }

            let displayName = friendlyAppName(pid: pid, bundleID: bundleID)
            if !displayName.isEmpty && !seen.contains(displayName) {
                seen.insert(displayName)
                names.append(displayName)
            }
        }

        return names
    }

    private func friendlyAppName(pid: pid_t, bundleID: String) -> String {
        if pid > 0, let running = NSRunningApplication(processIdentifier: pid),
           let localized = running.localizedName, !localized.isEmpty {
            return localized
        }
        let lower = bundleID.lowercased()
        if lower.contains("steam") { return "Steam" }
        if lower.contains("discord") { return "Discord" }
        if lower.contains("chrome") { return "Chrome" }
        if lower.contains("teams") { return "Microsoft Teams" }
        if lower.contains("zoom") { return "Zoom" }
        if !bundleID.isEmpty {
            let last = bundleID.split(separator: ".").last.map(String.init) ?? bundleID
            if last.lowercased() == "helper" {
                let parts = bundleID.split(separator: ".")
                if parts.count >= 2 {
                    return String(parts[parts.count - 2]).capitalized
                }
            }
            return last
        }
        return ""
    }

    // MARK: - CoreAudio Helpers

    private func readVolume(for deviceID: AudioDeviceID) -> Float? {
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &address),
           AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume) == noErr {
            return min(max(volume, 0), 1)
        }

        for element: UInt32 in [0, 1, 2] {
            var scalarAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &scalarAddr),
               AudioObjectGetPropertyData(deviceID, &scalarAddr, 0, nil, &size, &volume) == noErr {
                return min(max(volume, 0), 1)
            }
        }
        return nil
    }

    private func writeVolume(_ volume: Float, for deviceID: AudioDeviceID) -> Bool {
        var clamped = Float32(min(max(volume, 0), 1))
        let size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &address),
           AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &clamped) == noErr {
            return true
        }

        var wroteAny = false
        for element: UInt32 in [0, 1, 2] {
            var scalarAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &scalarAddr),
               AudioObjectSetPropertyData(deviceID, &scalarAddr, 0, nil, size, &clamped) == noErr {
                wroteAny = true
            }
        }
        return wroteAny
    }

    private func allAudioDeviceIDs() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }
        return ids
    }

    private func defaultDeviceID(selector: AudioObjectPropertySelector) -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID) == noErr,
              deviceID != 0 else {
            return nil
        }
        return deviceID
    }

    private func setDefaultDevice(_ deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> Bool {
        var mutable = deviceID
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &mutable
        ) == noErr
    }

    private func deviceName(for id: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr,
              let cfName = name?.takeUnretainedValue() else {
            return nil
        }
        return cfName as String
    }

    private func transportType(for id: AudioDeviceID) -> UInt32 {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport) == noErr else {
            return 0
        }
        return transport
    }

    private func nominalSampleRate(for id: AudioDeviceID) -> Double? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var rate: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &rate) == noErr else {
            return nil
        }
        return rate
    }

    private func channelCount(for id: AudioDeviceID, scope: AudioObjectPropertyScope) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else {
            return 0
        }
        let rawBuffer = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { rawBuffer.deallocate() }

        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, rawBuffer) == noErr else {
            return 0
        }
        let bufferList = rawBuffer.assumingMemoryBound(to: AudioBufferList.self)
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }
}
