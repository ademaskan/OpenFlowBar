import XCTest
@testable import OpenFlowCore

final class HeadphoneProtocolTests: XCTestCase {
    func testHandshakeFrameEncoding() {
        let frame = HeadphoneFrameBuilder.encode(
            headSecondByte: 0x01,
            command: HeadphoneCommand.handshake.rawValue,
            sequence: 1,
            payload: [0x01]
        )
        XCTAssertEqual(frame, [0x11, 0x01, 0x00, 0x4D, 0x00, 0x01, 0x00, 0x01, 0x5D, 0x01])
    }

    func testBatteryReadFrameEncoding() {
        let frame = HeadphoneFrameBuilder.encode(
            headSecondByte: 0x01,
            command: HeadphoneCommand.batteryAndVersion.rawValue,
            sequence: 2
        )
        XCTAssertEqual(frame, [0x11, 0x01, 0x00, 0x4E, 0x00, 0x00, 0x00, 0x02, 0x5C])
    }

    func testParseStreamingFrames() {
        var parser = HeadphoneFrameParser()
        let stream: [UInt8] = [
            0x01, 0x01, 0x00, 0x4D, 0x00, 0x01, 0x00, 0x01, 0x4D, 0x01,
            0x01, 0x01, 0x00, 0x4E, 0x00, 0x0A, 0x00, 0x02, 0x46,
            0x00, 0x01, 0x03, 0x00, 0x5A, 0x00, 0x00, 0x00, 0x00, 0x00,
            0x01, 0x01, 0x00, 0x5F, 0x00, 0x01, 0x00, 0x03, 0x5D, 0x00,
            0x01, 0x01, 0x00, 0x6A, 0x00, 0x01, 0x00, 0x04, 0x6F, 0x00,
            0x01, 0x01, 0x00, 0x77, 0x00, 0x01, 0x00, 0x05, 0x73, 0x00
        ]

        var frames: [HeadphoneFrame] = []
        for idx in stride(from: 0, to: stream.count, by: 4) {
            let end = min(idx + 4, stream.count)
            frames.append(contentsOf: parser.append(Array(stream[idx..<end])))
        }

        XCTAssertEqual(frames.count, 5)
        XCTAssertTrue(frames.allSatisfy { $0.xorValid })

        let battery = DeviceBatteryInfo.parse(payload: frames[1].payload)
        XCTAssertEqual(battery, DeviceBatteryInfo(batteryPercent: 90, firmwareVersion: "1.3.0"))

        XCTAssertEqual(ListenMode(protocolByte: frames[2].payload[0]), .off)
        XCTAssertEqual(EQPreset(rawValue: frames[3].payload[0]), .studio)
        XCTAssertEqual(frames[4].payload, [0x00])
    }

    func testParserSkipsGarbageAndFEFrames() {
        var parser = HeadphoneFrameParser()
        let feFrame = [UInt8](repeating: 0xAA, count: 12)
        let bytes: [UInt8] = [0x99, 0xFF, 0xFE] + feFrame + [
            0x01, 0x01, 0x00, 0x5F, 0x00, 0x01, 0x00, 0x03, 0x5D, 0x01
        ]
        let frames = parser.append(bytes)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames[0].command, .getListenMode)
        XCTAssertEqual(ListenMode(protocolByte: frames[0].payload[0]), .anc)
    }

    func testCustomEQReadEncodeAndParseRoundTrip() {
        let curve = CustomEQCurve.defaultTenBand
        let readPayload = curve.encodeReadPayload()
        XCTAssertEqual(readPayload, [
            0x00, 0x64, 0x00, 0xE5, 0x02, 0xAA, 0x04, 0xD0, 0x0A, 0x0A,
            0x0C, 0x23, 0x12, 0x21, 0x1A, 0x5D, 0x25, 0x4E, 0x38, 0xA4
        ])

        let flatPayload: [UInt8] = [
            0x01, 0x04, 0xB0, 0x00, 0x64, 0x00, 0x50,
            0x01, 0x04, 0xB0, 0x00, 0xE5, 0x00, 0x50,
            0x01, 0x04, 0xB0, 0x02, 0xAA, 0x00, 0x50,
            0x01, 0x04, 0xB0, 0x04, 0xD0, 0x00, 0x5A,
            0x01, 0x04, 0xB0, 0x0A, 0x0A, 0x00, 0x8C,
            0x01, 0x04, 0xB0, 0x0C, 0x23, 0x00, 0x8C,
            0x01, 0x04, 0xB0, 0x12, 0x21, 0x00, 0x96,
            0x01, 0x04, 0xB0, 0x1A, 0x5D, 0x00, 0xB4,
            0x01, 0x04, 0xB0, 0x25, 0x4E, 0x00, 0x6E,
            0x02, 0x04, 0xB0, 0x38, 0xA4, 0x00, 0x3C
        ]
        guard let parsed = CustomEQCurve.parse(payload: flatPayload) else {
            return XCTFail("Failed to parse 10-band EQ payload")
        }
        XCTAssertEqual(parsed.bands.count, 10)
        XCTAssertEqual(parsed.bands[9].filterType, 2)
        XCTAssertEqual(parsed.gainsDb, [Double](repeating: 0.0, count: 10))
        XCTAssertEqual(parsed.encodeWritePayload(), flatPayload)

        var modified = parsed
        modified.bands[0].gainDb = 2.5
        modified.bands[9].gainDb = -1.5
        let roundTrip = CustomEQCurve.parse(payload: modified.encodeWritePayload())
        XCTAssertEqual(roundTrip?.bands[0].gainDb, 2.5)
        XCTAssertEqual(roundTrip?.bands[9].gainDb, -1.5)
    }

    func testDeviceCatalogMatchesModels() {
        XCTAssertEqual(DeviceCatalog.match(deviceName: "1MORE SonoFlow").id, "hc905")
        XCTAssertFalse(DeviceCatalog.match(deviceName: "1MORE SonoFlow").supportsGameMode)

        XCTAssertEqual(DeviceCatalog.match(deviceName: "1MORE SonoFlow S").id, "hc905s")
        XCTAssertTrue(DeviceCatalog.match(deviceName: "1MORE SonoFlow S").supportsGameMode)
        XCTAssertTrue(DeviceCatalog.match(deviceName: "1MORE SonoFlow S").supportsSpatialAudio)

        XCTAssertEqual(DeviceCatalog.match(deviceName: "1MORE SonoFlow SE").id, "hc306")
        XCTAssertEqual(DeviceCatalog.match(deviceName: "1MORE Aero").ancSubModes, [.adaptive, .strong, .mild, .wind])
        XCTAssertEqual(DeviceCatalog.match(deviceName: "1MORE AERO Q32").id, "q32")
    }

    func testSemanticVersionComparison() {
        XCTAssertTrue(SemanticVersion(tag: "v1.0.1")! < SemanticVersion(tag: "v1.1.0")!)
        XCTAssertTrue(SemanticVersion(tag: "1.1.0")! < SemanticVersion(tag: "v2.0.0")!)
        XCTAssertEqual(SemanticVersion(tag: "v1.1.0"), SemanticVersion(tag: "1.1.0"))
    }
}
