import CoreAudio
import Foundation

struct AudioProfileState: Equatable {
    var isHFPMode: Bool = false
    var isHeadphoneDefaultInput: Bool = false
    var sampleRateHz: Double?
    var outputChannels: Int?
    var defaultInputName: String?

    func badgeText(language: AppLanguage) -> String? {
        if isHFPMode {
            return L10n.string("audio.hfp_badge", language: language)
        }
        if let sr = sampleRateHz, sr > 0 {
            let khz = sr / 1000.0
            let formatted = khz.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0f kHz", khz)
                : String(format: "%.1f kHz", khz)
            return "A2DP · \(formatted)"
        }
        return nil
    }
}

final class AudioProfileMonitor {
    func inspect(deviceNameHint: String) -> AudioProfileState {
        var state = AudioProfileState()
        let devices = allAudioDeviceIDs()

        if let defaultInput = defaultInputDeviceID() {
            let inputName = deviceName(for: defaultInput)
            state.defaultInputName = inputName
            if let inputName, inputName.localizedCaseInsensitiveContains(deviceNameHint) {
                state.isHeadphoneDefaultInput = true
            }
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
                break
            }
        }

        return state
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

        guard var newInput = targetID else { return false }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &newInput
        )
        return status == noErr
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

    private func defaultInputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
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
