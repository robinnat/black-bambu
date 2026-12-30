import Foundation

/// Why the print is paused or failed, when the printer says so.
public enum Incident: Equatable, Sendable {
    case user
    case filamentRunout
    case filamentStuck
    case frontCover
    case nozzleTemperature
    case bedTemperature
    case chamberTemperature
    case skippedStep
    case amsLost
    case fan
    case pauseInFile
    case nozzleWrapped
    case cutter
    case firstLayer
    case nozzleClogged
    case spaghetti
    case purgePile
    case plateMisplaced
    case homing
    case file
    case powerLoss
    /// A code the app does not know, written as on the screen: "0300-8004".
    case code(String)

    /// Cancelled by the person, this is not a fault.
    static let cancelCodes: Set<UInt32> = [0x0300_400C, 0x0500_400E]

    /// From `print_error`. The codes of the AMS start with 07xx, 12xx or 18xx (xx = unit).
    static func from(printError code: UInt32) -> Incident? {
        guard code != 0, !cancelCodes.contains(code) else { return nil }
        switch code {
        case 0x0300_8001: return .user
        case 0x0300_8013: return .pauseInFile
        case 0x0300_8004, 0x0300_8015: return .filamentRunout   // 8015: external spool
        case 0x0300_8005: return .frontCover
        case 0x0300_8008: return .nozzleTemperature
        case 0x0300_8009: return .bedTemperature
        case 0x0300_800B: return .cutter
        case 0x0300_8010: return .fan
        case 0x0300_8003: return .spaghetti
        case 0x0300_800A: return .purgePile
        case 0x0300_8014: return .nozzleWrapped
        case 0x0300_8002, 0x0C00_8001: return .firstLayer
        case 0x0300_8006, 0x0C00_8009: return .plateMisplaced
        case 0x0300_4006, 0x0300_801A, 0x0300_801E: return .nozzleClogged
        case 0x0300_4000: return .homing
        case 0x0500_4003, 0x0300_800E: return .file
        case 0x0300_8007: return .powerLoss
        default: break
        }
        if [0x07, 0x12, 0x18].contains(code >> 24) {
            switch code & 0xFFFF {
            case 0x8011, 0x801A: return .filamentRunout
            case 0x8003, 0x8010: return .filamentStuck
            default: break
            }
        }
        return .code(format(code))
    }

    /// From `stg_cur`, the current stage.
    static func from(stage: Int) -> Incident? {
        switch stage {
        case 6: return .filamentRunout
        case 16: return .user
        case 17: return .frontCover
        case 20: return .nozzleTemperature
        case 21: return .bedTemperature
        case 23: return .skippedStep
        case 26: return .amsLost
        case 27: return .fan
        case 28: return .chamberTemperature
        case 5, 30: return .pauseInFile
        case 32: return .nozzleWrapped
        case 33: return .cutter
        case 34: return .firstLayer
        case 35: return .nozzleClogged
        default: return nil
        }
    }

    static func format(_ code: UInt32) -> String {
        String(format: "%04X-%04X", code >> 16, code & 0xFFFF)
    }
}

/// What the printer does before the first layer.
public enum PreparationStep: Equatable, Sendable {
    case downloading(percent: Int)
    case homing, levelling, heatingBed, settingBedTemperature, heatingNozzle, heatingChamber, waitingForChamber, heatingFirstLayer, cooling
    case vibration, extrusionCalibration, motorNoise, nozzleOffset, calibrationLines
    case scanningBed, checkingPlate, cleaningNozzle
    case changingFilament, unloadingFilament, loadingFilament, preExtrusion, preparingAMS

    /// Nil: a stage the app has no name for.
    static func from(stage: Int) -> PreparationStep? {
        switch stage {
        case 1, 40, 47, 48: return .levelling
        case 2, 54: return .heatingBed
        case 3: return .vibration
        case 4: return .changingFilament
        case 7, 64: return .heatingNozzle
        case 8, 19: return .extrusionCalibration
        case 9: return .scanningBed
        case 11, 73: return .checkingPlate
        case 13: return .homing
        case 14: return .cleaningNozzle
        case 22: return .unloadingFilament
        case 24: return .loadingFilament
        case 25: return .motorNoise
        case 29, 69: return .cooling
        case 39: return .nozzleOffset
        case 49: return .heatingChamber
        case 50: return .settingBedTemperature   // it can go up as well as down
        case 51: return .calibrationLines
        case 58: return .heatingFirstLayer
        case 63: return .waitingForChamber
        case 76: return .preExtrusion
        case 77: return .preparingAMS
        default: return nil
        }
    }
}
