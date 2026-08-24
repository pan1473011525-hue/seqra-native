import AppKit
import SwiftUI

enum SeqraMotion {
    private static var reduce: Bool {
        AppSettings.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static var instant: Animation? {
        reduce ? .easeOut(duration: 0.04) : .easeOut(duration: 0.08)
    }

    static var selection: Animation? {
        reduce ? .easeOut(duration: 0.08) : .spring(duration: 0.22, bounce: 0.08)
    }

    static var press: Animation? { reduce ? .easeOut(duration: 0.05) : .spring(duration: 0.16, bounce: 0.12) }
    static var hover: Animation? { reduce ? .easeOut(duration: 0.06) : .easeOut(duration: 0.14) }
    static var reveal: Animation? { reduce ? .easeOut(duration: 0.06) : .easeOut(duration: 0.17) }
    static var popover: Animation? { reduce ? .easeOut(duration: 0.08) : .spring(duration: 0.20, bounce: 0.08) }
    static var collapse: Animation? { reduce ? .easeOut(duration: 0.08) : .easeOut(duration: 0.20) }
    static var page: Animation? { reduce ? .easeOut(duration: 0.08) : .easeOut(duration: 0.16) }
    static var sheet: Animation? { reduce ? .easeOut(duration: 0.08) : .easeOut(duration: 0.14) }
    static var detail: Animation? { reduce ? .easeOut(duration: 0.08) : .spring(duration: 0.22, bounce: 0.06) }
    static var listChange: Animation? { reduce ? .easeOut(duration: 0.08) : .spring(duration: 0.20, bounce: 0.05) }
    static var completion: Animation? { reduce ? .easeOut(duration: 0.08) : .spring(duration: 0.18, bounce: 0.10) }
    static var actionRevealDelay: TimeInterval { reduce ? 0.05 : 0.10 }
    static var hoverCancelGrace: TimeInterval { reduce ? 0.04 : 0.08 }
    static var grid: Animation? {
        reduce ? .easeOut(duration: 0.08) : .spring(duration: 0.20, bounce: 0.05)
    }
}
