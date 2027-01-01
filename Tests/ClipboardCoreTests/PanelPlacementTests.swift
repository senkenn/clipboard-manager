import CoreGraphics
import Testing
@testable import ClipboardCore

struct PanelPlacementTests {
    static let main = CGRect(x: 0, y: 0, width: 1800, height: 1130)
    static let right = CGRect(x: 1800, y: -200, width: 1920, height: 1055)
    static let leftSmall = CGRect(x: -1280, y: 300, width: 1280, height: 690)
    static let above = CGRect(x: 100, y: 1169, width: 2560, height: 1410)
    static let screens = [main, right, leftSmall, above]
    static let sizes = [CGSize(width: 760, height: 440), CGSize(width: 1100, height: 760)]

    static func displays(_ visible: [CGRect]) -> [PanelPlacement.Screen] {
        visible.map { PanelPlacement.Screen(frame: $0, visible: $0) }
    }

    private func check(_ anchor: CGRect, on screen: CGRect, _ screens: [CGRect], _ size: CGSize) {
        let frame = PanelPlacement.frame(anchor: anchor, desired: size, screens: Self.displays(screens))
        #expect(screen.contains(frame), "\(frame) leaves \(screen) for \(anchor)")
        #expect(!frame.intersects(anchor), "\(frame) covers \(anchor)")
        #expect(frame.width >= 300 && frame.height >= 300, "\(frame) is too small for \(anchor)")
    }

    @Test(arguments: screens, sizes)
    func fourCorners(screen: CGRect, size: CGSize) {
        for x in [screen.minX, screen.maxX - 2] {
            for y in [screen.minY, screen.maxY - 20] {
                check(CGRect(x: x, y: y, width: 2, height: 20), on: screen, Self.screens, size)
            }
        }
    }

    @Test(arguments: screens, sizes)
    func everyPositionOnEveryDisplay(screen: CGRect, size: CGSize) {
        for x in stride(from: screen.minX, to: screen.maxX - 2, by: 37) {
            for y in stride(from: screen.minY, to: screen.maxY - 20, by: 23) {
                check(CGRect(x: x, y: y, width: 2, height: 20), on: screen, Self.screens, size)
            }
        }
    }

    @Test func opensJustBelowTheCaretWhenThereIsRoom() {
        let frame = PanelPlacement.frame(anchor: CGRect(x: 300, y: 900, width: 2, height: 20),
                                         desired: Self.sizes[0], screens: Self.displays(Self.screens))
        #expect(frame == CGRect(x: 300, y: 900 - 6 - 440, width: 760, height: 440))
    }

    @Test func opensAboveTheCaretNearTheBottom() {
        let frame = PanelPlacement.frame(anchor: CGRect(x: 300, y: 50, width: 2, height: 20),
                                         desired: Self.sizes[0], screens: Self.displays(Self.screens))
        #expect(frame.minY == 76)
    }

    @Test func anchorUnderTheMenuBarUsesTheVisibleArea() {
        let anchor = CGRect(x: 900, y: 1140, width: 12, height: 18)
        let frame = PanelPlacement.frame(anchor: anchor, desired: Self.sizes[0], screens: Self.displays([Self.main]))
        #expect(Self.main.contains(frame) && !frame.intersects(anchor))
    }

    @Test func pointerNearAnEdgeStaysOnItsOwnDisplay() {
        let main = PanelPlacement.Screen(frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                         visible: CGRect(x: 0, y: 0, width: 1512, height: 949))
        let left = PanelPlacement.Screen(frame: CGRect(x: -1280, y: 262, width: 1280, height: 720),
                                         visible: CGRect(x: -1280, y: 262, width: 1280, height: 720))
        let above = PanelPlacement.Screen(frame: CGRect(x: 0, y: 982, width: 1512, height: 900),
                                          visible: CGRect(x: 0, y: 982, width: 1512, height: 867))
        for screen in [main, left, above] {
            for x in [screen.frame.minX, screen.frame.minX + 4, screen.frame.maxX - 4, screen.frame.maxX - 1] {
                for y in [screen.frame.minY + 1, screen.frame.minY + 4, screen.frame.maxY - 4, screen.frame.maxY] {
                    let pointer = CGRect(x: x, y: y - 18, width: 12, height: 18)
                    let frame = PanelPlacement.frame(anchor: pointer, desired: Self.sizes[0],
                                                     screens: [main, left, above])
                    #expect(screen.visible.contains(frame), "\(frame) leaves \(screen.visible) for \(pointer)")
                    #expect(!frame.intersects(pointer.intersection(screen.frame)), "\(frame) covers \(pointer)")
                }
            }
        }
    }
}
