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
                        Thread.sleep(forTimeInterval: 0.05)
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
                for action in actions {
                    guard let kind = action["kind"] as? String, let x = action["x"] as? Double, let y = action["y"] as? Double else { throw NSError(domain: "Invalid event action", code: 1) }
                    let point = CGPoint(x: x, y: y)
                    let event: CGEvent?
                    if kind == "capture" {
                        guard let name = action["name"] as? String, name.hasSuffix(".png"), !name.contains("/") else { throw NSError(domain: "Invalid capture filename", code: 1) }
                        let capture = Process(); capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                        capture.arguments = ["-x", "-l", String(number), directory.appendingPathComponent(name).path]
                        try capture.run(); capture.waitUntilExit()
                        guard capture.terminationStatus == 0 else { throw NSError(domain: "Audit-window screenshot unavailable", code: 1) }
                        continue
                    }
                    if kind == "scroll" {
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
                    Thread.sleep(forTimeInterval: action["delay"] as? Double ?? 0.07)
                }
                try FileManager.default.removeItem(at: request)
                try JSONSerialization.data(withJSONObject: ["ok": true]).write(to: response, options: .atomic)
            } catch {
                do { try FileManager.default.removeItem(at: request) } catch { print("request cleanup: \(error)") }
                try JSONSerialization.data(withJSONObject: ["ok": false, "error": String(describing: error)]).write(to: response, options: .atomic)
            }
        }
    }
}
