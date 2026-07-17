import SwiftUI

enum SeqraMotion {
    static var selection: Animation? {
        AppSettings.reduceMotion ? .easeOut(duration: 0.08) : .easeOut(duration: 0.16)
    }

    static var press: Animation? { AppSettings.reduceMotion ? .easeOut(duration: 0.06) : .easeOut(duration: 0.10) }
    static var hover: Animation? { AppSettings.reduceMotion ? .easeOut(duration: 0.06) : .easeOut(duration: 0.15) }
    static var reveal: Animation? { AppSettings.reduceMotion ? .easeOut(duration: 0.06) : .easeOut(duration: 0.17) }
    static var popover: Animation? { AppSettings.reduceMotion ? .easeOut(duration: 0.08) : .easeOut(duration: 0.18) }
    static var collapse: Animation? { AppSettings.reduceMotion ? .easeOut(duration: 0.08) : .easeOut(duration: 0.20) }
    static var actionRevealDelay: TimeInterval { AppSettings.reduceMotion ? 0.06 : 0.15 }
    static var grid: Animation? {
        AppSettings.reduceMotion ? .easeOut(duration: 0.08) : .easeOut(duration: 0.20)
    }
}
