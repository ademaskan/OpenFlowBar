import Foundation

public enum HeadphoneCommand: UInt16, CaseIterable, Sendable {
    case handshake = 0x004D
    case batteryAndVersion = 0x004E
    case setEQParameters = 0x0053
    case getEQParameters = 0x0054
    case setListenMode = 0x005E
    case getListenMode = 0x005F
    case setEQPreset = 0x0069
    case getEQPreset = 0x006A
    case setConnectionMode = 0x006B
    case getConnectionMode = 0x006C
    case setDualDevice = 0x0076
    case getDualDevice = 0x0077
    case setSpatialAudio = 0x0082
    case getSpatialAudio = 0x0083
}

public enum ListenMode: UInt8, CaseIterable, Identifiable, Sendable {
    case anc = 0x01
    case transparency = 0x03
    case off = 0x00

    public var id: UInt8 { rawValue }

    public var localizationKey: String {
        switch self {
        case .anc: return "mode.anc"
        case .transparency: return "mode.transparency"
        case .off: return "mode.off"
        }
    }

    public var shortLocalizationKey: String {
        switch self {
        case .anc: return "mode.anc.short"
        case .transparency: return "mode.transparency.short"
        case .off: return "mode.off.short"
        }
    }

    public var symbolName: String {
        switch self {
        case .anc: return "waveform.circle.fill"
        case .transparency: return "person.wave.2.fill"
        case .off: return "minus.circle"
        }
    }

    public var nextCycled: ListenMode {
        switch self {
        case .anc: return .transparency
        case .transparency: return .off
        case .off: return .anc
        }
    }

    public init?(protocolByte: UInt8) {
        switch protocolByte {
        case 0x00:
            self = .off
        case 0x01, 0x02, 0x04, 0x07:
            self = .anc
        case 0x03, 0x05, 0x06:
            self = .transparency
        default:
            return nil
        }
    }
}

public enum ANCStrength: UInt8, CaseIterable, Identifiable, Sendable {
    case adaptive = 0x07
    case strong = 0x01
    case mild = 0x02
    case wind = 0x04

    public var id: UInt8 { rawValue }

    public var localizationKey: String {
        switch self {
        case .adaptive: return "anc.strength.adaptive"
        case .strong: return "anc.strength.strong"
        case .mild: return "anc.strength.mild"
        case .wind: return "anc.strength.wind"
        }
    }
}

public enum ConnectionMode: UInt8, CaseIterable, Identifiable, Sendable {
    case standard = 0x00
    case game = 0x01
    case ldac = 0x02

    public var id: UInt8 { rawValue }

    public var localizationKey: String {
        switch self {
        case .standard: return "conn.mode.standard"
        case .game: return "conn.mode.game"
        case .ldac: return "conn.mode.ldac"
        }
    }
}

public enum EQPreset: UInt8, CaseIterable, Identifiable, Sendable {
    case studio = 0x00
    case bassReducer = 0x01
    case bassBooster = 0x02
    case acoustic = 0x03
    case classical = 0x04
    case podcast = 0x05
    case deep = 0x06
    case electronic = 0x07
    case hipHop = 0x08
    case lounge = 0x09
    case pop = 0x0A
    case voiceEnhancement = 0x0B
    case custom = 0x0C

    public var id: UInt8 { rawValue }

    public static var selectablePresets: [EQPreset] {
        allCases.filter { $0 != .custom }
    }

    public var title: String {
        switch self {
        case .studio: return "Studio"
        case .bassReducer: return "Bass Reducer"
        case .bassBooster: return "Bass Booster"
        case .acoustic: return "Acoustic"
        case .classical: return "Classical"
        case .podcast: return "Podcast"
        case .deep: return "Deep"
        case .electronic: return "Electronic"
        case .hipHop: return "Hip-Hop"
        case .lounge: return "Lounge"
        case .pop: return "Pop"
        case .voiceEnhancement: return "Voice"
        case .custom: return "Custom"
        }
    }
}

public struct CustomEQBand: Equatable, Identifiable, Sendable {
    public let id: Int
    public let filterType: UInt8
    public let frequencyHz: UInt16
    public let qFactor: UInt16
    public var gainDb: Double
    public let zeroRawGain: Int

    public static let defaultZeroRawGain: Int = 1200
    public static let minGainDb: Double = -3.0
    public static let maxGainDb: Double = 3.0

    public init(
        id: Int,
        filterType: UInt8,
        frequencyHz: UInt16,
        qFactor: UInt16,
        gainDb: Double = 0.0,
        zeroRawGain: Int = CustomEQBand.defaultZeroRawGain
    ) {
        self.id = id
        self.filterType = filterType
        self.frequencyHz = frequencyHz
        self.qFactor = qFactor
        self.gainDb = min(max(gainDb, Self.minGainDb), Self.maxGainDb)
        self.zeroRawGain = zeroRawGain
    }

    public var frequencyLabel: String {
        if frequencyHz >= 1000 {
            let khz = Double(frequencyHz) / 1000.0
            if khz >= 10 {
                return String(format: "%.0fk", khz)
            }
            let rounded = (khz * 10).rounded() / 10
            if rounded.truncatingRemainder(dividingBy: 1) == 0 {
                return String(format: "%.0fk", rounded)
            }
            return String(format: "%.1fk", rounded)
        }
        return "\(frequencyHz)"
    }

    public var rawGain: UInt16 {
        let clamped = min(max(gainDb, Self.minGainDb), Self.maxGainDb)
        let raw = zeroRawGain + Int((clamped * 100.0).rounded())
        return UInt16(min(max(raw, 0), Int(UInt16.max)))
    }

    public static func gainDb(fromRaw raw: UInt16, zeroRawGain: Int = CustomEQBand.defaultZeroRawGain) -> Double {
        let delta = Double(Int(raw) - zeroRawGain) / 100.0
        let rounded = (delta * 10.0).rounded() / 10.0
        return min(max(rounded, minGainDb), maxGainDb)
    }
}

public struct CustomEQCurve: Equatable, Sendable {
    public var bands: [CustomEQBand]

    public static let defaultTenBand = CustomEQCurve(bands: [
        CustomEQBand(id: 0, filterType: 1, frequencyHz: 100, qFactor: 80),
        CustomEQBand(id: 1, filterType: 1, frequencyHz: 229, qFactor: 80),
        CustomEQBand(id: 2, filterType: 1, frequencyHz: 682, qFactor: 80),
        CustomEQBand(id: 3, filterType: 1, frequencyHz: 1232, qFactor: 90),
        CustomEQBand(id: 4, filterType: 1, frequencyHz: 2570, qFactor: 140),
        CustomEQBand(id: 5, filterType: 1, frequencyHz: 3107, qFactor: 140),
        CustomEQBand(id: 6, filterType: 1, frequencyHz: 4641, qFactor: 150),
        CustomEQBand(id: 7, filterType: 1, frequencyHz: 6749, qFactor: 180),
        CustomEQBand(id: 8, filterType: 1, frequencyHz: 9550, qFactor: 110),
        CustomEQBand(id: 9, filterType: 2, frequencyHz: 14500, qFactor: 60)
    ])

    public static let sonoFlowSECurve = CustomEQCurve(bands: [
        CustomEQBand(id: 0, filterType: 1, frequencyHz: 100, qFactor: 40),
        CustomEQBand(id: 1, filterType: 1, frequencyHz: 250, qFactor: 120),
        CustomEQBand(id: 2, filterType: 1, frequencyHz: 1000, qFactor: 100),
        CustomEQBand(id: 3, filterType: 1, frequencyHz: 1475, qFactor: 180),
        CustomEQBand(id: 4, filterType: 1, frequencyHz: 2600, qFactor: 140),
        CustomEQBand(id: 5, filterType: 1, frequencyHz: 3700, qFactor: 60),
        CustomEQBand(id: 6, filterType: 1, frequencyHz: 5500, qFactor: 100),
        CustomEQBand(id: 7, filterType: 1, frequencyHz: 6800, qFactor: 300),
        CustomEQBand(id: 8, filterType: 1, frequencyHz: 9550, qFactor: 100),
        CustomEQBand(id: 9, filterType: 2, frequencyHz: 13000, qFactor: 60)
    ])

    public static let sonoFlowSCurve = CustomEQCurve(bands: [
        CustomEQBand(id: 0, filterType: 1, frequencyHz: 68, qFactor: 60, zeroRawGain: 1500),
        CustomEQBand(id: 1, filterType: 1, frequencyHz: 288, qFactor: 70, zeroRawGain: 1500),
        CustomEQBand(id: 2, filterType: 1, frequencyHz: 682, qFactor: 80, zeroRawGain: 1500),
        CustomEQBand(id: 3, filterType: 1, frequencyHz: 1600, qFactor: 90, zeroRawGain: 1500),
        CustomEQBand(id: 4, filterType: 1, frequencyHz: 2000, qFactor: 100, zeroRawGain: 1500),
        CustomEQBand(id: 5, filterType: 1, frequencyHz: 3560, qFactor: 140, zeroRawGain: 1500),
        CustomEQBand(id: 6, filterType: 1, frequencyHz: 4800, qFactor: 150, zeroRawGain: 1500),
        CustomEQBand(id: 7, filterType: 1, frequencyHz: 7192, qFactor: 200, zeroRawGain: 1500),
        CustomEQBand(id: 8, filterType: 1, frequencyHz: 9300, qFactor: 220, zeroRawGain: 1500),
        CustomEQBand(id: 9, filterType: 1, frequencyHz: 13236, qFactor: 200, zeroRawGain: 1500)
    ])

    public static let aeroCurve = CustomEQCurve(bands: [
        CustomEQBand(id: 0, filterType: 1, frequencyHz: 69, qFactor: 60),
        CustomEQBand(id: 1, filterType: 1, frequencyHz: 282, qFactor: 70),
        CustomEQBand(id: 2, filterType: 1, frequencyHz: 682, qFactor: 80),
        CustomEQBand(id: 3, filterType: 1, frequencyHz: 1234, qFactor: 90),
        CustomEQBand(id: 4, filterType: 1, frequencyHz: 2013, qFactor: 100),
        CustomEQBand(id: 5, filterType: 1, frequencyHz: 3107, qFactor: 140),
        CustomEQBand(id: 6, filterType: 1, frequencyHz: 4641, qFactor: 150),
        CustomEQBand(id: 7, filterType: 1, frequencyHz: 6794, qFactor: 200),
        CustomEQBand(id: 8, filterType: 1, frequencyHz: 9815, qFactor: 220),
        CustomEQBand(id: 9, filterType: 1, frequencyHz: 14053, qFactor: 200)
    ])

    public init(bands: [CustomEQBand]) {
        self.bands = bands
    }

    public var gainsDb: [Double] {
        bands.map(\.gainDb)
    }

    public mutating func apply(gainsDb: [Double]) {
        for idx in 0..<min(bands.count, gainsDb.count) {
            bands[idx].gainDb = min(max(gainsDb[idx], CustomEQBand.minGainDb), CustomEQBand.maxGainDb)
        }
    }

    public mutating func resetFlat() {
        for idx in bands.indices {
            bands[idx].gainDb = 0.0
        }
    }

    public func encodeReadPayload() -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(bands.count * 2)
        for band in bands {
            bytes.append(UInt8((band.frequencyHz >> 8) & 0xFF))
            bytes.append(UInt8(band.frequencyHz & 0xFF))
        }
        return bytes
    }

    public func encodeWritePayload() -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(bands.count * 7)
        for band in bands {
            let raw = band.rawGain
            bytes.append(band.filterType)
            bytes.append(UInt8((raw >> 8) & 0xFF))
            bytes.append(UInt8(raw & 0xFF))
            bytes.append(UInt8((band.frequencyHz >> 8) & 0xFF))
            bytes.append(UInt8(band.frequencyHz & 0xFF))
            bytes.append(UInt8((band.qFactor >> 8) & 0xFF))
            bytes.append(UInt8(band.qFactor & 0xFF))
        }
        return bytes
    }

    public static func parse(payload: [UInt8], zeroRawGain: Int = CustomEQBand.defaultZeroRawGain) -> CustomEQCurve? {
        guard payload.count >= 7, payload.count % 7 == 0 else { return nil }
        let count = payload.count / 7
        var parsed: [CustomEQBand] = []
        parsed.reserveCapacity(count)
        for idx in 0..<count {
            let base = idx * 7
            let filterType = payload[base]
            let rawGain = (UInt16(payload[base + 1]) << 8) | UInt16(payload[base + 2])
            let hz = (UInt16(payload[base + 3]) << 8) | UInt16(payload[base + 4])
            let q = (UInt16(payload[base + 5]) << 8) | UInt16(payload[base + 6])
            parsed.append(CustomEQBand(
                id: idx,
                filterType: filterType,
                frequencyHz: hz,
                qFactor: q,
                gainDb: CustomEQBand.gainDb(fromRaw: rawGain, zeroRawGain: zeroRawGain),
                zeroRawGain: zeroRawGain
            ))
        }
        return CustomEQCurve(bands: parsed)
    }
}

public struct DeviceModelProfile: Equatable, Sendable {
    public let id: String
    public let displayModelCode: String
    public let ancSubModes: [ANCStrength]
    public let supportsTransparency: Bool
    public let supportsGameMode: Bool
    public let supportsSpatialAudio: Bool
    public let supportsDualDevice: Bool
    public let supportsCustomEQ: Bool
    public let defaultCustomEQ: CustomEQCurve
    public let eqZeroRawGain: Int

    public init(
        id: String,
        displayModelCode: String,
        ancSubModes: [ANCStrength],
        supportsTransparency: Bool = true,
        supportsGameMode: Bool = false,
        supportsSpatialAudio: Bool = false,
        supportsDualDevice: Bool = true,
        supportsCustomEQ: Bool = true,
        defaultCustomEQ: CustomEQCurve = .defaultTenBand,
        eqZeroRawGain: Int = CustomEQBand.defaultZeroRawGain
    ) {
        self.id = id
        self.displayModelCode = displayModelCode
        self.ancSubModes = ancSubModes
        self.supportsTransparency = supportsTransparency
        self.supportsGameMode = supportsGameMode
        self.supportsSpatialAudio = supportsSpatialAudio
        self.supportsDualDevice = supportsDualDevice
        self.supportsCustomEQ = supportsCustomEQ
        self.defaultCustomEQ = defaultCustomEQ
        self.eqZeroRawGain = eqZeroRawGain
    }
}

public enum DeviceCatalog {
    public static let sonoFlow = DeviceModelProfile(
        id: "hc905",
        displayModelCode: "HC905",
        ancSubModes: [.strong],
        supportsGameMode: false,
        supportsSpatialAudio: false,
        supportsDualDevice: true,
        supportsCustomEQ: true,
        defaultCustomEQ: .defaultTenBand,
        eqZeroRawGain: 1200
    )

    public static let sonoFlowSE = DeviceModelProfile(
        id: "hc306",
        displayModelCode: "HC306",
        ancSubModes: [.strong],
        supportsGameMode: false,
        supportsSpatialAudio: false,
        supportsDualDevice: true,
        supportsCustomEQ: true,
        defaultCustomEQ: .sonoFlowSECurve,
        eqZeroRawGain: 1200
    )

    public static let sonoFlowS = DeviceModelProfile(
        id: "hc905s",
        displayModelCode: "HC905S",
        ancSubModes: [.strong],
        supportsGameMode: true,
        supportsSpatialAudio: true,
        supportsDualDevice: true,
        supportsCustomEQ: true,
        defaultCustomEQ: .sonoFlowSCurve,
        eqZeroRawGain: 1500
    )

    public static let sonoFlowQC30 = DeviceModelProfile(
        id: "qc30",
        displayModelCode: "QC30",
        ancSubModes: [.strong],
        supportsGameMode: true,
        supportsSpatialAudio: true,
        supportsDualDevice: true,
        supportsCustomEQ: true,
        defaultCustomEQ: .sonoFlowSCurve,
        eqZeroRawGain: 1500
    )

    public static let aero = DeviceModelProfile(
        id: "es903",
        displayModelCode: "ES903",
        ancSubModes: [.adaptive, .strong, .mild, .wind],
        supportsGameMode: false,
        supportsSpatialAudio: true,
        supportsDualDevice: true,
        supportsCustomEQ: true,
        defaultCustomEQ: .aeroCurve,
        eqZeroRawGain: 1200
    )

    public static let evo = DeviceModelProfile(
        id: "eh902",
        displayModelCode: "EH902",
        ancSubModes: [.adaptive, .strong, .mild, .wind],
        supportsGameMode: false,
        supportsSpatialAudio: false,
        supportsDualDevice: true,
        supportsCustomEQ: true,
        defaultCustomEQ: .aeroCurve,
        eqZeroRawGain: 1200
    )

    public static let comfoBudsPro = DeviceModelProfile(
        id: "es901",
        displayModelCode: "ES901",
        ancSubModes: [.strong, .mild, .wind],
        supportsGameMode: false,
        supportsSpatialAudio: true,
        supportsDualDevice: false,
        supportsCustomEQ: false,
        defaultCustomEQ: .defaultTenBand,
        eqZeroRawGain: 1200
    )

    public static let aeroQ32 = DeviceModelProfile(
        id: "q32",
        displayModelCode: "Q32",
        ancSubModes: [.strong],
        supportsGameMode: true,
        supportsSpatialAudio: true,
        supportsDualDevice: true,
        supportsCustomEQ: false,
        defaultCustomEQ: .defaultTenBand,
        eqZeroRawGain: 1200
    )

    public static let q50 = DeviceModelProfile(
        id: "q50",
        displayModelCode: "Q50",
        ancSubModes: [.strong, .mild, .wind],
        supportsGameMode: true,
        supportsSpatialAudio: false,
        supportsDualDevice: true,
        supportsCustomEQ: false,
        defaultCustomEQ: .defaultTenBand,
        eqZeroRawGain: 1200
    )

    public static func match(deviceName: String) -> DeviceModelProfile {
        let lower = deviceName.lowercased()
        if lower.contains("sonoflow") {
            if lower.contains("qc30") { return sonoFlowQC30 }
            if lower.contains("se") { return sonoFlowSE }
            if lower.hasSuffix(" s") || lower.contains("sonoflow s") || lower.contains("pro") { return sonoFlowS }
            return sonoFlow
        }
        if lower.contains("q32") { return aeroQ32 }
        if lower.contains("aero") { return aero }
        if lower.contains("evo") { return evo }
        if lower.contains("comfobuds pro") { return comfoBudsPro }
        if lower.contains("q50") { return q50 }
        return sonoFlow
    }
}

public struct SavedEQProfile: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var gainsDb: [Double]

    public init(id: UUID = UUID(), name: String, gainsDb: [Double]) {
        self.id = id
        self.name = name
        self.gainsDb = gainsDb
    }
}

public enum MenuBarDisplayStyle: String, CaseIterable, Identifiable, Sendable {
    case iconModeBattery = "icon_mode_battery"
    case iconAndBattery = "icon_battery"
    case iconOnly = "icon_only"

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .iconModeBattery: return "settings.menubar.icon_mode_battery"
        case .iconAndBattery: return "settings.menubar.icon_battery"
        case .iconOnly: return "settings.menubar.icon_only"
        }
    }
}

public struct SemanticVersion: Comparable, Equatable, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init?(tag: String) {
        let cleaned = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "v", with: "", options: [.anchored, .caseInsensitive])
        let parts = cleaned.split(separator: ".").compactMap { Int($0) }
        guard !parts.isEmpty else { return nil }
        self.major = parts[0]
        self.minor = parts.count > 1 ? parts[1] : 0
        self.patch = parts.count > 2 ? parts[2] : 0
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public struct DeviceBatteryInfo: Equatable, Sendable {
    public let batteryPercent: Int
    public let firmwareVersion: String

    public init(batteryPercent: Int, firmwareVersion: String) {
        self.batteryPercent = batteryPercent
        self.firmwareVersion = firmwareVersion
    }

    public static func parse(payload: [UInt8]) -> DeviceBatteryInfo? {
        guard payload.count >= 5 else { return nil }
        let version = "\(payload[1]).\(payload[2]).\(payload[3])"
        var battery = Int(payload[4])
        if battery == 0, payload.count >= 9, payload[8] > 0 {
            battery = Int(payload[8])
        }
        battery = min(max(battery, 0), 100)
        return DeviceBatteryInfo(batteryPercent: battery, firmwareVersion: version)
    }
}

public struct HeadphoneFrame: Equatable, Sendable {
    public let head: (UInt8, UInt8)
    public let commandRaw: UInt16
    public let sequence: UInt16
    public let payload: [UInt8]
    public let xorValid: Bool

    public var command: HeadphoneCommand? {
        HeadphoneCommand(rawValue: commandRaw)
    }

    public static func == (lhs: HeadphoneFrame, rhs: HeadphoneFrame) -> Bool {
        lhs.head.0 == rhs.head.0 &&
        lhs.head.1 == rhs.head.1 &&
        lhs.commandRaw == rhs.commandRaw &&
        lhs.sequence == rhs.sequence &&
        lhs.payload == rhs.payload &&
        lhs.xorValid == rhs.xorValid
    }
}

public struct HeadphoneFrameBuilder: Sendable {
    private var sequence: UInt16 = 0
    public let headSecondByte: UInt8

    public init(headSecondByte: UInt8 = 0x01) {
        self.headSecondByte = headSecondByte
    }

    public mutating func build(command: HeadphoneCommand, payload: [UInt8] = []) -> [UInt8] {
        sequence &+= 1
        return Self.encode(
            headSecondByte: headSecondByte,
            command: command.rawValue,
            sequence: sequence,
            payload: payload
        )
    }

    public static func encode(
        headSecondByte: UInt8 = 0x01,
        command: UInt16,
        sequence: UInt16,
        payload: [UInt8] = []
    ) -> [UInt8] {
        var bytes: [UInt8] = [
            0x11, headSecondByte,
            UInt8((command >> 8) & 0xFF), UInt8(command & 0xFF),
            UInt8((payload.count >> 8) & 0xFF), UInt8(payload.count & 0xFF),
            UInt8((sequence >> 8) & 0xFF), UInt8(sequence & 0xFF)
        ]
        let checksum = bytes.reduce(UInt8(0), ^)
        bytes.append(checksum)
        bytes.append(contentsOf: payload)
        return bytes
    }
}

public struct HeadphoneFrameParser: Sendable {
    private var buffer: [UInt8] = []

    public init() {}

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: false)
    }

    public mutating func append(_ bytes: [UInt8]) -> [HeadphoneFrame] {
        buffer.append(contentsOf: bytes)
        var frames: [HeadphoneFrame] = []

        while !buffer.isEmpty {
            if buffer[0] == 0xFE {
                if buffer.count < 13 {
                    break
                }
                buffer.removeFirst(13)
                continue
            }

            guard buffer[0] == 0x01 else {
                buffer.removeFirst()
                continue
            }

            guard buffer.count >= 9 else {
                break
            }

            let second = buffer[1]
            let cmd = (UInt16(buffer[2]) << 8) | UInt16(buffer[3])
            let payloadLen = Int((UInt16(buffer[4]) << 8) | UInt16(buffer[5]))
            let seq = (UInt16(buffer[6]) << 8) | UInt16(buffer[7])
            let receivedXor = buffer[8]
            let expectedXor = buffer[0..<8].reduce(UInt8(0), ^)
            let xorValid = (receivedXor == expectedXor)

            let knownHead = (second == 0x00 || second == 0x01)
            let knownCommand = HeadphoneCommand(rawValue: cmd) != nil

            if payloadLen > 256 || (!knownHead && !xorValid) || (!xorValid && !knownCommand) {
                buffer.removeFirst()
                continue
            }

            let totalLen = 9 + payloadLen
            guard buffer.count >= totalLen else {
                break
            }

            let payload = Array(buffer[9..<totalLen])
            buffer.removeFirst(totalLen)

            frames.append(HeadphoneFrame(
                head: (0x01, second),
                commandRaw: cmd,
                sequence: seq,
                payload: payload,
                xorValid: xorValid
            ))
        }

        return frames
    }
}
