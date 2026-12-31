import AppKit
import CoreGraphics
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

let args = CommandLine.arguments
guard args.count >= 2 else {
    fail("usage: perch-probe display | window <pid> | move <x> <y> | click <x> <y>")
}

switch args[1] {
case "display":
    let bounds = CGDisplayBounds(CGMainDisplayID())
    print("\(Int(bounds.width)) \(Int(bounds.height))")

case "window":
    guard args.count >= 3, let pid = Int32(args[2]) else { fail("window requires a pid") }
    let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    var best: CGRect?
    for info in infos {
        guard let owner = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, owner == pid else { continue }
        guard let dict = info[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: dict as CFDictionary),
              rect.width >= 100, rect.height >= 50 else { continue }
        if best == nil || rect.width * rect.height > best!.width * best!.height {
            best = rect
        }
    }
    guard let rect = best else { exit(1) }
    print("\(Int(rect.origin.x.rounded())) \(Int(rect.origin.y.rounded())) \(Int(rect.width.rounded())) \(Int(rect.height.rounded()))")

case "move":
    guard args.count >= 4, let x = Double(args[2]), let y = Double(args[3]) else { fail("move requires x y") }
    let point = CGPoint(x: x, y: y)
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)

case "click":
    guard args.count >= 4, let x = Double(args[2]), let y = Double(args[3]) else { fail("click requires x y") }
    let point = CGPoint(x: x, y: y)
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(80_000)
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(60_000)
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)

default:
    fail("unknown command \(args[1])")
}
