import AppKit
import CoreGraphics
import Foundation

@main
@MainActor
struct NativeEventRelay {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw NSError(domain: "request directory required", code: 1) }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let request = directory.appendingPathComponent("request.json"), response = directory.appendingPathComponent("response.json")
        func dragTrace(_ label: String) {
            let board = NSPasteboard(name: .drag)
            let text = board.string(forType: .string)
            let value = text?.hasPrefix("00000000-0000-4000-8000-") == true ? (text ?? "nil") : "<no fixture UUID>"
            let line = "NATIVE_DRAG_PASTEBOARD phase=\(label) count=\(board.changeCount) types=\(String(describing: board.types)) source=\(value) pressed=\(NSEvent.pressedMouseButtons)\n"
            FileHandle.standardOutput.write(Data(line.utf8))
        }
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            if !FileManager.default.fileExists(atPath: request.path) { Thread.sleep(forTimeInterval: 0.02); continue }
            do {
                let value = try JSONSerialization.jsonObject(with: Data(contentsOf: request))
                guard let object = value as? [String: Any], let pid = object["pid"] as? Int,
                    let bundle = object["bundle"] as? String, bundle.hasPrefix("com.seqra.audit."),
                    let number = object["window"] as? Int, let actions = object["actions"] as? [[String: Any]],
                    let target = NSRunningApplication(processIdentifier: pid_t(pid)), target.bundleIdentifier == bundle else {
                    throw NSError(domain: "Audit target bundle/PID guard rejected request: \(value)", code: 1)
                }
                if NSWorkspace.shared.frontmostApplication?.processIdentifier != target.processIdentifier {
                    target.activate(options: [.activateAllWindows])
                    for _ in 0..<15 {
                        if NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier { break }
                        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                    }
                }
                guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier == target.processIdentifier, front.bundleIdentifier == bundle else {
                    throw NSError(domain: "Audit foreground guard rejected request; front=\(String(describing: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)) target=\(bundle) finished=\(target.isFinishedLaunching)", code: 1)
                }
                guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
                    windows.contains(where: { ($0[kCGWindowNumber as String] as? Int) == number && ($0[kCGWindowOwnerPID as String] as? Int) == pid }) else {
                    throw NSError(domain: "Audit visible window guard rejected request", code: 1)
                }
                guard CGPreflightPostEventAccess() else { throw NSError(domain: "CGEvent posting permission is unavailable", code: 1) }
                func requireForeground() throws {
                    guard let current = NSWorkspace.shared.frontmostApplication, current.processIdentifier == target.processIdentifier,
                        current.bundleIdentifier == bundle,
                        let currentWindows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
                        let frontWindow = currentWindows.first(where: { ($0[kCGWindowLayer as String] as? Int) == 0 }),
                        (frontWindow[kCGWindowNumber as String] as? Int) == number,
                        (frontWindow[kCGWindowOwnerPID as String] as? Int) == pid else {
                        throw NSError(domain: "Audit frontmost window changed during event sequence", code: 1)
                    }
                }
                var pressedButtons: [UInt32: (CGEventType, CGMouseButton, CGPoint)] = [:]
                var pressedKeys: Set<CGKeyCode> = []
                defer {
                    // A failed per-event guard must not leave a synthetic button held.
                    // Global delivery is allowed only while the same audit window is frontmost.
                    let currentWindows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
                    let frontWindow = currentWindows?.first(where: { ($0[kCGWindowLayer as String] as? Int) == 0 })
                    let sameWindow = NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier &&
                        (frontWindow?[kCGWindowNumber as String] as? Int) == number &&
                        (frontWindow?[kCGWindowOwnerPID as String] as? Int) == pid
                    func release(_ event: CGEvent) {
                        if sameWindow { event.post(tap: .cghidEventTap) }
                        else { event.postToPid(target.processIdentifier) }
                    }
                    for (_, (type, button, point)) in pressedButtons {
                        if let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button) { release(event) }
                        else { print("NATIVE_EVENT_RELEASE_FAILED mouse=\(button.rawValue)") }
                    }
                    for code in pressedKeys {
                        if let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) { release(event) }
                        else { print("NATIVE_EVENT_RELEASE_FAILED key=\(code)") }
                    }
                }
                var responseValue: [String: Any] = ["ok": true]
                for action in actions {
                    try requireForeground()
                    guard let kind = action["kind"] as? String, let x = action["x"] as? Double, let y = action["y"] as? Double else { throw NSError(domain: "Invalid event action", code: 1) }
                    let point = CGPoint(x: x, y: y)
                    let event: CGEvent?
                    if kind == "dragAndPan" {
                        guard let sourceID = action["source"] as? String else { throw NSError(domain: "Adaptive drag source is missing", code: 1) }
                        var lastPoint = point
                        var didRelease = false
                        func mouse(_ type: CGEventType, _ location: CGPoint) throws {
                            try requireForeground()
                            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: location, mouseButton: .left) else { throw NSError(domain: "Cannot create adaptive drag mouse event", code: 1) }
                            event.setIntegerValueField(.mouseEventClickState, value: 1)
                            event.post(tap: .cghidEventTap)
                            lastPoint = location
                        }
                        defer {
                            if !didRelease, let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: lastPoint, mouseButton: .left) {
                                // Cancellation is sent only to the verified audit process if focus changed.
                                let currentWindows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
                                let frontWindow = currentWindows?.first(where: { ($0[kCGWindowLayer as String] as? Int) == 0 })
                                if NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier &&
                                    (frontWindow?[kCGWindowNumber as String] as? Int) == number &&
                                    (frontWindow?[kCGWindowOwnerPID as String] as? Int) == pid { up.post(tap: .cghidEventTap) }
                                else { up.postToPid(target.processIdentifier) }
                            }
                        }
                        let dragPasteboard = NSPasteboard(name: .drag)
                        let previousDragChange = dragPasteboard.changeCount
                        dragTrace("adaptive-before-down")
                        try mouse(.mouseMoved, point)
                        try mouse(.leftMouseDown, point)
                        Thread.sleep(forTimeInterval: 0.2)
                        try mouse(.leftMouseDragged, CGPoint(x: point.x + 20, y: point.y))
                        Thread.sleep(forTimeInterval: 0.2)
                        let startDeadline = Date().addingTimeInterval(1)
                        while (dragPasteboard.changeCount == previousDragChange || dragPasteboard.string(forType: .string) != sourceID) && Date() < startDeadline {
                            try requireForeground()
                            RunLoop.main.run(until: Date().addingTimeInterval(0.04))
                        }
                        guard dragPasteboard.changeCount != previousDragChange, dragPasteboard.string(forType: .string) == sourceID else {
                            throw NSError(domain: "Native drag did not start with the expected fixture source", code: 1)
                        }
                        dragTrace("adaptive-after-single20px-start")
                        for iteration in 0..<18 {
                            dragTrace("adaptive-pan-\(iteration)")
                            try requireForeground()
                            let feedback = directory.appendingPathComponent("drag-frame.json")
                            if FileManager.default.fileExists(atPath: feedback.path) {
                                let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: feedback))
                                if let frame = raw as? [String: Any], frame["source"] as? String == sourceID,
                                   frame["outside"] as? Bool == true, frame["mounted"] as? Bool == true,
                                   frame["target"] is String, frame["x"] is Double, frame["y"] is Double {
                                    // During NSDraggingSession, continue sending real tracking events
                                    // while consulting current geometry; a quiet file alone can be stale.
                                    let approachStart = lastPoint
                                    var finalDestination = ""
                                    for step in 1...12 {
                                        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: feedback))
                                        guard let current = raw as? [String: Any], let x = current["x"] as? Double, let y = current["y"] as? Double,
                                            let destination = current["target"] as? String else { throw NSError(domain: "Live drag destination disappeared", code: 1) }
                                        let fraction = Double(step) / 12
                                        try mouse(.leftMouseDragged, CGPoint(x: approachStart.x + (x - approachStart.x) * fraction,
                                            y: approachStart.y + (y - approachStart.y) * fraction))
                                        finalDestination = destination
                                        Thread.sleep(forTimeInterval: 0.06)
                                    }
                                    var previous = try Data(contentsOf: feedback)
                                    var quietSince = Date()
                                    let quietDeadline = Date().addingTimeInterval(3)
                                    var settled = false
                                    while Date() < quietDeadline {
                                        let current = try Data(contentsOf: feedback)
                                        guard let value = try JSONSerialization.jsonObject(with: current) as? [String: Any],
                                            value["source"] as? String == sourceID, value["outside"] as? Bool == true,
                                            value["mounted"] as? Bool == true, let destination = value["target"] as? String,
                                            let x = value["x"] as? Double, let y = value["y"] as? Double else {
                                            throw NSError(domain: "Actual drag lost its source or live target during tracking", code: 1)
                                        }
                                        try mouse(.leftMouseDragged, CGPoint(x: x, y: y))
                                        finalDestination = destination
                                        if current != previous { previous = current; quietSince = Date() }
                                        else if Date().timeIntervalSince(quietSince) >= 0.5,
                                            let module = value["targetModule"] as? String, value["targetedModule"] as? String == module {
                                            FileHandle.standardOutput.write(Data("NATIVE_DRAG_READY target=\(destination) expectedModule=\(module) actualTargetedModule=\(module) point=\(lastPoint)\n".utf8))
                                            settled = true; break
                                        }
                                        Thread.sleep(forTimeInterval: 0.05)
                                    }
                                    guard settled else { throw NSError(domain: "Actual drag target did not become settled and targeted", code: 1) }
                                    dragTrace("adaptive-before-up")
                                    try mouse(.leftMouseUp, lastPoint)
                                    didRelease = true
                                    responseValue["dropTarget"] = finalDestination
                                    break
                                }
                            }
                            guard let wheel = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: -120, wheel3: 0) else { throw NSError(domain: "Cannot create adaptive drag wheel event", code: 1) }
                            wheel.location = lastPoint
                            wheel.post(tap: .cghidEventTap)
                            Thread.sleep(forTimeInterval: 0.22)
                        }
                        guard didRelease else { throw NSError(domain: "Actual drag did not produce an offscreen mounted source and visible destination before timeout", code: 1) }
                        Thread.sleep(forTimeInterval: 0.25)
                        dragTrace("adaptive-after-up")
                        continue
                    }
                    if kind == "capture" {
                        guard let name = action["name"] as? String, name.hasSuffix(".png"), !name.contains("/") else { throw NSError(domain: "Invalid capture filename", code: 1) }
                        let capture = Process(); capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                        capture.arguments = ["-x", "-l", String(number), directory.appendingPathComponent(name).path]
                        try capture.run(); capture.waitUntilExit()
                        guard capture.terminationStatus == 0 else { throw NSError(domain: "Audit-window screenshot unavailable", code: 1) }
                        continue
                    }
                    if kind == "keyDown" || kind == "keyUp" {
                        guard let code = action["keyCode"] as? Int, (0...127).contains(code) else { throw NSError(domain: "Invalid native key code", code: 1) }
                        event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: kind == "keyDown")
                    } else if kind == "scroll" {
                        event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                            wheel1: Int32(action["dy"] as? Int ?? 0), wheel2: Int32(action["dx"] as? Int ?? 0), wheel3: 0)
                        event?.location = point
                        if let phase = action["phase"] as? Int { event?.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase)) }
                    } else {
                        let map: [String: (CGEventType, CGMouseButton)] = ["move": (.mouseMoved, .left), "down": (.leftMouseDown, .left), "drag": (.leftMouseDragged, .left), "up": (.leftMouseUp, .left), "middleDown": (.otherMouseDown, .center), "middleDrag": (.otherMouseDragged, .center), "middleUp": (.otherMouseUp, .center)]
                        guard let (type, button) = map[kind] else { throw NSError(domain: "Unknown event kind", code: 1) }
                        event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)
                        event?.setIntegerValueField(.mouseEventDeltaX, value: Int64(action["dx"] as? Int ?? 0))
                        event?.setIntegerValueField(.mouseEventDeltaY, value: Int64(action["dy"] as? Int ?? 0))
                        event?.setIntegerValueField(.mouseEventClickState, value: 1)
                    }
                    guard let event else { throw NSError(domain: "Unable to construct CGEvent", code: 1) }
                    event.post(tap: .cghidEventTap)
                    if kind == "down" || kind == "drag" { pressedButtons[CGMouseButton.left.rawValue] = (.leftMouseUp, .left, point) }
                    else if kind == "up" { pressedButtons.removeValue(forKey: CGMouseButton.left.rawValue) }
                    else if kind == "middleDown" || kind == "middleDrag" { pressedButtons[CGMouseButton.center.rawValue] = (.otherMouseUp, .center, point) }
                    else if kind == "middleUp" { pressedButtons.removeValue(forKey: CGMouseButton.center.rawValue) }
                    else if let code = action["keyCode"] as? Int, (0...127).contains(code) {
                        if kind == "keyDown" { pressedKeys.insert(CGKeyCode(code)) }
                        else if kind == "keyUp" { pressedKeys.remove(CGKeyCode(code)) }
                    }
                    Thread.sleep(forTimeInterval: action["delay"] as? Double ?? 0.07)
                    if ["down", "drag", "up"].contains(kind) { dragTrace("ordinary-" + kind) }
                }
                try FileManager.default.removeItem(at: request)
                try JSONSerialization.data(withJSONObject: responseValue).write(to: response, options: .atomic)
            } catch {
                do { try FileManager.default.removeItem(at: request) } catch { print("request cleanup: \(error)") }
                try JSONSerialization.data(withJSONObject: ["ok": false, "error": String(describing: error)]).write(to: response, options: .atomic)
            }
        }
    }
}
