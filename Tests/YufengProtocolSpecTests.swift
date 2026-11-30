import Foundation
import XCTest

/**
 * 誉风土豆 BLE 协议帧解码与边界容错单元测试
 */
final class YufengProtocolSpecTests: XCTestCase {
    func testDecodeBalancedModeTelemetryFrame() {
        let hex = "A5 23 25 3A 50 28 00 E4 01 2D 00 00 00 D2 00 85 02 65"
        let result = YufengProtocolSpec.decodeHexFrame(hex)

        guard case .telemetry(let telemetry) = result else {
            XCTFail("期望成功解析 18 字节遥测帧，实际结果: \(result)")
            return
        }

        XCTAssertEqual(telemetry.controllerTempC, 38.5, accuracy: 0.001)
        XCTAssertEqual(telemetry.fanDutyPercent, 45)
        XCTAssertEqual(telemetry.fanRpms, [0, 2100, 6450])
        XCTAssertEqual(telemetry.peakFanRpm, 6450)
        XCTAssertEqual(telemetry.stopTempC, 35)
        XCTAssertEqual(telemetry.startTempC, 37)
        XCTAssertEqual(telemetry.fullTempC, 58)
        XCTAssertEqual(telemetry.warnTempC, 80)
        XCTAssertEqual(telemetry.initialPowerPercent, 40)
        XCTAssertTrue(telemetry.isForwardDirection)
        XCTAssertEqual(telemetry.controlMode, .tempControl)
        XCTAssertEqual(telemetry.presetMode, .balanced)
    }

    func testDecodeTurboReverseHighTempFrame() {
        let hex = "A5 23 25 3A 46 01 11 36 03 64 05 B0 04 78 05 46 05 F8"
        let result = YufengProtocolSpec.decodeHexFrame(hex)

        guard case .telemetry(let telemetry) = result else {
            XCTFail("期望成功解析转把高温帧，实际结果: \(result)")
            return
        }

        XCTAssertEqual(telemetry.controllerTempC, 72.3, accuracy: 0.001)
        XCTAssertEqual(telemetry.fanDutyPercent, 100)
        XCTAssertEqual(telemetry.fanRpms, [12000, 14000, 13500])
        XCTAssertFalse(telemetry.isForwardDirection)
        XCTAssertEqual(telemetry.controlMode, .turbo)
        XCTAssertEqual(telemetry.presetMode, .turbo)
    }

    func testDecodeNegativeTempSilentModeFrame() {
        let hex = "A5 23 25 44 55 14 00 4A 00 00 00 00 00 00 00 00 00 3F"
        let result = YufengProtocolSpec.decodeHexFrame(hex)

        guard case .telemetry(let telemetry) = result else {
            XCTFail("期望成功解析低温静音帧，实际结果: \(result)")
            return
        }

        XCTAssertEqual(telemetry.controllerTempC, -2.5, accuracy: 0.001)
        XCTAssertEqual(telemetry.fanDutyPercent, 0)
        XCTAssertEqual(telemetry.fanRpms, [0, 0, 0])
        XCTAssertEqual(telemetry.presetMode, .silent)
    }

    func testDecodePerformanceModeFrame() {
        let hex = "A5 00 05 0A 50 64 00 FD 01 64 00 20 03 00 00 00 00 48"
        let result = YufengProtocolSpec.decodeHexFrame(hex)

        guard case .telemetry(let telemetry) = result else {
            XCTFail("期望成功解析暴力模式帧，实际结果: \(result)")
            return
        }

        XCTAssertEqual(telemetry.controllerTempC, 41.0, accuracy: 0.001)
        XCTAssertEqual(telemetry.fanRpms, [8000, 0, 0])
        XCTAssertEqual(telemetry.presetMode, .performance)
    }

    func testDecodeShortAckFrames() {
        XCTAssertEqual(YufengProtocolSpec.decodeHexFrame("A5 AA"), .shortAck(.unlocked))
        XCTAssertEqual(YufengProtocolSpec.decodeHexFrame("A5 A5"), .shortAck(.locked))
    }

    func testRejectMalformedAndBadChecksumFrames() {
        if case .invalid = YufengProtocolSpec.decodeFrame(Data()) {
            // 空帧合法拒绝
        } else {
            XCTFail("空帧不应解码成功")
        }

        if case .invalid = YufengProtocolSpec.decodeHexFrame("A5 23 25 3A") {
            // 残缺帧合法拒绝
        } else {
            XCTFail("残缺帧不应解码成功")
        }

        // 尾字节校验和故意篡改
        if case .invalid = YufengProtocolSpec.decodeHexFrame("A5 23 25 3A 50 28 00 E4 01 2D 00 00 00 D2 00 85 02 66") {
            // 坏校验和合法拒绝
        } else {
            XCTFail("校验和错误帧不应解码成功")
        }

        // 非 0xA5 帧头
        if case .invalid = YufengProtocolSpec.decodeHexFrame("5A 23 25 3A 50 28 00 E4 01 2D 00 00 00 D2 00 85 02 65") {
            // 非法帧头合法拒绝
        } else {
            XCTFail("非 0xA5 帧头不应解码成功")
        }
    }

    func testPreferredDeviceNameMatching() {
        XCTAssertTrue(YufengProtocolSpec.isPreferredDeviceName("YuFeng          "))
        XCTAssertTrue(YufengProtocolSpec.isPreferredDeviceName("YuF_M5"))
        XCTAssertTrue(YufengProtocolSpec.isPreferredDeviceName("誉风土豆风扇"))
        XCTAssertFalse(YufengProtocolSpec.isPreferredDeviceName("Apple Watch"))
    }
}
