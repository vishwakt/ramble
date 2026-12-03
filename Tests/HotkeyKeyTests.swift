import XCTest

final class HotkeyKeyTests: XCTestCase {
    func testEachKeyReadsOnlyItsOwnBit() {
        // Device-dependent flags as macOS reports them while each key is held (plus the generic modifier bit).
        let held: [HotkeyKey: UInt] = [
            .rightOption: 0x80000 | 0x40,
            .rightCommand: 0x100000 | 0x10,
            .rightControl: 0x40000 | 0x2000,
            .fn: 0x800000,
        ]
        for key in HotkeyKey.allCases {
            for (other, flags) in held {
                XCTAssertEqual(key.isDown(flags: flags), key == other, "\(key) with \(other) held")
            }
            XCTAssertFalse(key.isDown(flags: 0))
        }
    }

    func testLeftOptionDoesNotTriggerRightOption() {
        XCTAssertFalse(HotkeyKey.rightOption.isDown(flags: 0x80000 | 0x20))  // NX_DEVICELALTKEYMASK
    }

    func testKeyCodesAreDistinct() {
        XCTAssertEqual(Set(HotkeyKey.allCases.map(\.keyCode)).count, HotkeyKey.allCases.count)
    }
}
