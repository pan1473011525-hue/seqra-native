import AppKit
import ApplicationServices

func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success else { return nil }
    return value
}
func string(_ node: AXUIElement, _ key: String) -> String { attribute(node, key) as? String ?? "" }
func children(_ node: AXUIElement) -> [AXUIElement] { attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
func tree(_ node: AXUIElement) -> [AXUIElement] {
    var nodes: [AXUIElement] = []
    func walk(_ candidate: AXUIElement, depth: Int) {
        guard depth < 45, nodes.count < 20_000,
              !nodes.contains(where: { CFEqual($0, candidate) }) else { return }
        // A window's malformed back-reference must not traverse the app/menu
        // tree, which contains unrelated system and recent-document entries.
        let role = string(candidate, kAXRoleAttribute)
        guard role != kAXApplicationRole && role != kAXMenuBarRole else { return }
        nodes.append(candidate)
        for child in children(candidate) { walk(child, depth: depth + 1) }
    }
    walk(node, depth: 0)
    return nodes
}
let arguments = CommandLine.arguments
guard arguments.count >= 3, let pid = Int32(arguments[1]),
      let runningApp = NSRunningApplication(processIdentifier: pid),
      runningApp.bundleIdentifier?.hasPrefix("com.seqra.audit.ui.") == true else { print("REFUSED_NON_AUDIT_APP"); exit(2) }
let app = AXUIElementCreateApplication(pid)
AXUIElementSetMessagingTimeout(app, 10)
func name(_ node: AXUIElement) -> String {
    for key in [kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute] { let value = string(node, key); if !value.isEmpty { return value } }
    return ""
}
// Screenshots still work when AX is unavailable; the audit process guard above
// applies to this read-only CGWindow lookup as well.
if arguments[2] == "window-id" {
    guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
          let window = windows.first(where: { ($0[kCGWindowOwnerPID as String] as? Int32) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }),
          let number = window[kCGWindowNumber as String] as? Int else { print("WINDOW_ID_MISSING"); exit(9) }
    print(number)
    exit(0)
}
if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.loginwindow" {
    print("SESSION_LOCKED: unlock the macOS session before native interaction checks")
    exit(10)
}
if ["press", "press-sheet", "select-file"].contains(arguments[2]), NSWorkspace.shared.frontmostApplication?.processIdentifier != pid {
    runningApp.activate(options: [.activateAllWindows])
    for _ in 0..<20 {
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == pid { break }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { print("AUDIT_APP_NOT_FRONTMOST"); exit(11) }
}
var rawWindows: [AXUIElement] = []
var windows: [AXUIElement] = []
for attempt in 0..<10 {
    rawWindows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
    windows = rawWindows.filter { !CFEqual($0, app) && string($0, kAXRoleAttribute) == kAXWindowRole }
    if !windows.isEmpty { break }
    if attempt < 9 { Thread.sleep(forTimeInterval: 0.1) }
}
if arguments[2] == "diagnose" || windows.isEmpty {
    print("AX_ROOTS pid=\(pid) trusted=\(AXIsProcessTrusted()) applicationRole=\(string(app, kAXRoleAttribute)) rawCount=\(rawWindows.count) windowCount=\(windows.count)")
    for (index, node) in rawWindows.prefix(10).enumerated() {
        var nodePID: pid_t = 0
        let pidResult = AXUIElementGetPid(node, &nodePID)
        print("AX_ROOT index=\(index) role=\(string(node, kAXRoleAttribute)) equalApplication=\(CFEqual(node, app)) pid=\(nodePID) pidResult=\(pidResult.rawValue)")
    }
    if arguments[2] == "diagnose" { exit(windows.isEmpty ? 3 : 0) }
}
guard !windows.isEmpty else { print("NO_AX_WINDOWS"); exit(3) }
let nodes = windows.flatMap { tree($0) }
switch arguments[2] {
case "snapshot":
    for node in nodes { print("\(string(node, kAXRoleAttribute))|\(name(node))") }
case "press", "press-sheet":
    guard arguments.count > 3 else { print("BUTTON_NAME_MISSING"); exit(4) }
    let sheetTitles = ["取消": "导入 JSON 任务", "备份并替换任务": "导入 JSON 任务", "知道了": "未能保存修改"]
    let sheetTitle = arguments[2] == "press-sheet" ? sheetTitles[arguments[3]] : nil
    let buttonNodes: [AXUIElement]
    if arguments[2] == "press-sheet" {
        guard let sheetTitle, let sheet = nodes.first(where: {
            string($0, kAXRoleAttribute) == kAXSheetRole && tree($0).contains(where: { name($0) == sheetTitle })
        }) else { print("EXPECTED_SHEET_MISSING"); exit(4) }
        buttonNodes = tree(sheet)
    } else { buttonNodes = nodes }
    guard let node = buttonNodes.first(where: {
        [kAXButtonRole, kAXRadioButtonRole, kAXCheckBoxRole].contains(string($0, kAXRoleAttribute)) &&
            (sheetTitle != nil ? name($0) == arguments[3] : name($0).hasPrefix(arguments[3]))
    }) else { print("BUTTON_MISSING prefix=\(arguments[3])"); exit(4) }
    let pressedName = name(node)
    let result = AXUIElementPerformAction(node, kAXPressAction as CFString)
    print("AX_PRESS \(pressedName) result=\(result.rawValue)")
    if let sheetTitle {
        // Some SwiftUI alert actions destroy their AX element before replying.
        // A non-success code is never enough: independently verify dismissal.
        guard result == .success || result == .attributeUnsupported else { exit(5) }
        let deadline = Date().addingTimeInterval(3)
        repeat {
            let currentWindows = (attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).filter { string($0, kAXRoleAttribute) == kAXWindowRole }
            let current = currentWindows.flatMap { tree($0) }
            let remains = current.contains(where: {
                string($0, kAXRoleAttribute) == kAXSheetRole && tree($0).contains(where: { name($0) == sheetTitle })
            })
            let readableBackground = ["导入 JSON", "导出 JSON"].allSatisfy { label in
                current.contains(where: { string($0, kAXRoleAttribute) == kAXButtonRole && name($0) == label })
            }
            if !currentWindows.isEmpty && readableBackground && !remains && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                print("AX_SHEET_DISMISSED title=\(sheetTitle) originalResult=\(result.rawValue)")
                exit(0)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        print("EXPECTED_SHEET_STILL_PRESENT_OR_UNREADABLE"); exit(5)
    }
    if result != .success && !(result == .cannotComplete && ["导入 JSON", "导出 JSON"].contains(arguments[3])) { exit(5) }
case "select-file":
    guard arguments.count > 3 else { print("FILE_NAME_MISSING"); exit(6) }
    // The file browser populates asynchronously after the modal window appears.
    var fileRow: AXUIElement?
    let deadline = Date().addingTimeInterval(3)
    repeat {
        let currentWindows = (attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).filter { string($0, kAXRoleAttribute) == kAXWindowRole }
        fileRow = currentWindows.flatMap { tree($0) }.first(where: {
            string($0, kAXRoleAttribute) == kAXRowRole && tree($0).contains(where: { name($0) == arguments[3] })
        })
        if fileRow != nil { break }
        Thread.sleep(forTimeInterval: 0.1)
    } while Date() < deadline
    guard let row = fileRow else { print("FILE_ROW_MISSING"); exit(6) }
    let result = AXUIElementSetAttributeValue(row, kAXSelectedAttribute as CFString, kCFBooleanTrue)
    print("AX_SELECT_FILE result=\(result.rawValue)"); if result != .success { exit(7) }
default: exit(8)
}
