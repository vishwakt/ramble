import Foundation

/// Keys that can start dictation. All are modifier keys, so holding one alone types nothing.
enum HotkeyKey: String, CaseIterable, Identifiable {
    case rightOption, fn, rightCommand, rightControl

    var id: String { rawValue }

    /// Virtual key code (kVK_* in Carbon's Events.h).
    var keyCode: UInt16 {
        switch self {
        case .rightOption: 0x3D
        case .fn: 0x3F
        case .rightCommand: 0x36
        case .rightControl: 0x3E
        }
    }

    /// Bit in NSEvent.modifierFlags that is set while this exact key is down.
    /// Right-side keys use the device-specific masks from IOLLEvent.h, so the left key does not count.
    var downMask: UInt {
        switch self {
        case .rightOption: 0x40  // NX_DEVICERALTKEYMASK
        case .fn: 1 << 23  // NSEventModifierFlagFunction
        case .rightCommand: 0x10  // NX_DEVICERCMDKEYMASK
        case .rightControl: 0x2000  // NX_DEVICERCTLKEYMASK
        }
    }

    func isDown(flags: UInt) -> Bool { flags & downMask != 0 }

    var name: String {
        switch self {
        case .rightOption: "Right ⌥ Option"
        case .fn: "fn / 🌐 Globe"
        case .rightCommand: "Right ⌘ Command"
        case .rightControl: "Right ⌃ Control (external keyboards)"
        }
    }

    var shortName: String {
        switch self {
        case .rightOption: "Right ⌥"
        case .fn: "fn"
        case .rightCommand: "Right ⌘"
        case .rightControl: "Right ⌃"
        }
    }
}
