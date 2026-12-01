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

    func testDecodeWaterTurboModeFrame() {
        let hex = "A5 23 25 3A 50 14 01 E4 01 32 00 58 02 44 02 00 00 9E"
        let result = YufengProtocolSpec.decodeHexFrame(hex)

        guard case .telemetry(let telemetry) = result else {
            XCTFail("期望成功解析水冷转把帧，实际结果: \(result)")
            return
        }

        XCTAssertEqual(telemetry.controllerTempC, 38.5, accuracy: 0.001)
        XCTAssertEqual(telemetry.fanDutyPercent, 50)
        XCTAssertEqual(telemetry.fanRpms, [6000, 5800, 0])
        XCTAssertEqual(telemetry.initialPowerPercent, 20)
        XCTAssertEqual(telemetry.controlMode, .turbo)
        XCTAssertEqual(telemetry.presetMode, .waterTurbo)
    }

    func testEncodeFivePresetAndEmergencyCommands() throws {
        XCTAssertEqual(
            try YufengProtocolSpec.encodeConfigCommand(.silent),
            Data([0x5A, 0x23, 0x25, 0x44, 0x50, 0x14, 0x00, 0xF0])
        )
        XCTAssertEqual(
            try YufengProtocolSpec.encodeConfigCommand(.balanced),
            Data([0x5A, 0x23, 0x25, 0x3A, 0x50, 0x28, 0x00, 0xFA])
        )
        XCTAssertEqual(
            try YufengProtocolSpec.encodeConfigCommand(.performance),
            Data([0x5A, 0x00, 0x05, 0x0A, 0x50, 0x64, 0x00, 0xC3])
        )
        XCTAssertEqual(
            try YufengProtocolSpec.encodeConfigCommand(.turbo),
            Data([0x5A, 0x23, 0x25, 0x3A, 0x50, 0x01, 0x01, 0xD4])
        )
        XCTAssertEqual(
            try YufengProtocolSpec.encodeConfigCommand(.waterTurbo),
            Data([0x5A, 0x23, 0x25, 0x3A, 0x50, 0x14, 0x01, 0xE7])
        )
        XCTAssertEqual(
            try YufengProtocolSpec.encodeConfigCommand(.emergencyStop),
            Data([0x5A, 0x44, 0x46, 0x50, 0x55, 0x32, 0x00, 0x61])
        )
    }

    func testEncodeCustomReverseTurboConfigAndFlags() throws {
        let config = YufengFanConfig(
            stopTempC: 30,
            startTempC: 35,
            fullTempC: 60,
            warnTempC: 85,
            initialPowerPercent: 50,
            isForwardDirection: false,
            controlMode: .turbo
        )
        XCTAssertEqual(
            try YufengProtocolSpec.encodeConfigCommand(config),
            Data([0x5A, 0x1E, 0x23, 0x3C, 0x55, 0x32, 0x11, 0x15])
        )
    }

    func testConfigValidationRejectsInvalidRangesAndDeltas() {
        let badStopStartDelta = YufengFanConfig(
            stopTempC: 36,
            startTempC: 37,
            fullTempC: 58,
            warnTempC: 80,
            initialPowerPercent: 40,
            isForwardDirection: true,
            controlMode: .tempControl
        )
        XCTAssertThrowsError(try YufengProtocolSpec.encodeConfigCommand(badStopStartDelta)) { error in
            XCTAssertEqual(error as? YufengConfigValidationError, .startMustExceedStopBy2)
        }

        let badStartFullDelta = YufengFanConfig(
            stopTempC: 35,
            startTempC: 37,
            fullTempC: 41,
            warnTempC: 80,
            initialPowerPercent: 40,
            isForwardDirection: true,
            controlMode: .tempControl
        )
        XCTAssertThrowsError(try YufengProtocolSpec.encodeConfigCommand(badStartFullDelta)) { error in
            XCTAssertEqual(error as? YufengConfigValidationError, .fullMustExceedStartBy5)
        }

        let outOfRangePower = YufengFanConfig(
            stopTempC: 35,
            startTempC: 37,
            fullTempC: 58,
            warnTempC: 80,
            initialPowerPercent: 101,
            isForwardDirection: true,
            controlMode: .tempControl
        )
        XCTAssertThrowsError(try YufengProtocolSpec.encodeConfigCommand(outOfRangePower)) { error in
            XCTAssertEqual(error as? YufengConfigValidationError, .initialPowerOutOfRange)
        }

        let outOfRangeTemp = YufengFanConfig(
            stopTempC: 35,
            startTempC: 37,
            fullTempC: 100,
            warnTempC: 80,
            initialPowerPercent: 40,
            isForwardDirection: true,
            controlMode: .tempControl
        )
        XCTAssertThrowsError(try YufengProtocolSpec.encodeConfigCommand(outOfRangeTemp)) { error in
            XCTAssertEqual(error as? YufengConfigValidationError, .fullTempOutOfRange)
        }
    }

    func testEncodeRenameCommand() throws {
        let data = try YufengProtocolSpec.encodeRenameCommand(suffix: "eng")
        XCTAssertEqual(data.count, 18)
        XCTAssertEqual(data.prefix(2), Data([0x5A, 0xC9]))
        XCTAssertEqual(String(data: data.dropFirst(2), encoding: .ascii), "YuFeng          ")

        XCTAssertThrowsError(try YufengProtocolSpec.encodeRenameCommand(suffix: "12345678901234")) { error in
            XCTAssertEqual(error as? YufengConfigValidationError, .invalidDeviceName)
        }
        XCTAssertThrowsError(try YufengProtocolSpec.encodeRenameCommand(suffix: "中文")) { error in
            XCTAssertEqual(error as? YufengConfigValidationError, .invalidDeviceName)
        }
    }

    func testEncodeSetPasswordAndUnlockCommands() throws {
        XCTAssertEqual(
            try YufengProtocolSpec.encodeSetPasswordCommand(0),
            Data([0x5A, 0xCA, 0x00, 0x00])
        )
        XCTAssertEqual(
            try YufengProtocolSpec.encodeSetPasswordCommand(12345),
            Data([0x5A, 0xCA, 0x30, 0x39])
        )
        XCTAssertEqual(
            try YufengProtocolSpec.encodeUnlockCommand(12345),
            Data([0x5A, 0xCB, 0x30, 0x39])
        )

        XCTAssertThrowsError(try YufengProtocolSpec.encodeSetPasswordCommand(50001)) { error in
            XCTAssertEqual(error as? YufengConfigValidationError, .invalidPassword)
        }
        XCTAssertThrowsError(try YufengProtocolSpec.encodeUnlockCommand(0)) { error in
            XCTAssertEqual(error as? YufengConfigValidationError, .invalidUnlockPassword)
        }
    }

    func testPresetGridModesOrderAndMapping() {
        XCTAssertEqual(
            YufengPresetMode.allGridModes,
            [.silent, .balanced, .performance, .turbo, .waterTurbo, .custom]
        )
        XCTAssertEqual(
            YufengPresetMode.selectablePresets,
            [.silent, .balanced, .performance, .turbo, .waterTurbo]
        )
        for mode in YufengPresetMode.selectablePresets {
            XCTAssertNotNil(YufengFanConfig.preset(mode))
        }
        XCTAssertNil(YufengFanConfig.preset(.custom))
    }

    func testFanConfigInferredPresetAndCustomFlag() {
        XCTAssertEqual(YufengFanConfig.silent.inferredPresetMode, .silent)
        XCTAssertFalse(YufengFanConfig.silent.isCustomModeConfig)

        XCTAssertEqual(YufengFanConfig.balanced.inferredPresetMode, .balanced)
        XCTAssertFalse(YufengFanConfig.balanced.isCustomModeConfig)

        XCTAssertEqual(YufengFanConfig.performance.inferredPresetMode, .performance)
        XCTAssertFalse(YufengFanConfig.performance.isCustomModeConfig)

        XCTAssertEqual(YufengFanConfig.turbo.inferredPresetMode, .turbo)
        XCTAssertFalse(YufengFanConfig.turbo.isCustomModeConfig)

        XCTAssertEqual(YufengFanConfig.waterTurbo.inferredPresetMode, .waterTurbo)
        XCTAssertFalse(YufengFanConfig.waterTurbo.isCustomModeConfig)

        let customConfig = YufengFanConfig(
            stopTempC: 32,
            startTempC: 36,
            fullTempC: 55,
            warnTempC: 78,
            initialPowerPercent: 30,
            isForwardDirection: true,
            controlMode: .tempControl
        )
        XCTAssertEqual(customConfig.inferredPresetMode, .custom)
        XCTAssertTrue(customConfig.isCustomModeConfig)

        let turboCustomTemps = YufengFanConfig(
            stopTempC: 30,
            startTempC: 34,
            fullTempC: 52,
            warnTempC: 80,
            initialPowerPercent: 15,
            isForwardDirection: true,
            controlMode: .turbo
        )
        XCTAssertEqual(turboCustomTemps.inferredPresetMode, .turbo)
        XCTAssertFalse(turboCustomTemps.isCustomModeConfig)
    }
}
