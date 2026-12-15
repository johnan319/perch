import AppKit
import SwiftUI

// MARK: - Screen / notch measurements

struct NotchMetrics: Equatable {
    var screenFrame: CGRect
    var notchWidth: CGFloat
    var notchHeight: CGFloat
    var hasNotch: Bool

    /// The screen containing the notch if there is one, otherwise the main screen.
    static func current() -> NotchMetrics {
        let screens = NSScreen.screens
        let notched = screens.first { isNotched($0) }
        guard let screen = notched ?? NSScreen.main ?? screens.first else {
            return NotchMetrics(screenFrame: .init(x: 0, y: 0, width: 1512, height: 982),
                                notchWidth: 220, notchHeight: 38, hasNotch: false)
        }
        if isNotched(screen),
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           screen.safeAreaInsets.top > 0 {
            let w = screen.frame.width - left.width - right.width
            let h = screen.safeAreaInsets.top
            return NotchMetrics(screenFrame: screen.frame, notchWidth: w, notchHeight: h, hasNotch: true)
        }
        // Notch-less Macs and external displays: a top-centre floating pill.
        return NotchMetrics(screenFrame: screen.frame, notchWidth: 208, notchHeight: 30, hasNotch: false)
    }

    private static func isNotched(_ screen: NSScreen) -> Bool {
        screen.safeAreaInsets.top > 0 && screen.auxiliaryTopLeftArea != nil && screen.auxiliaryTopRightArea != nil
    }

    var windowWidth: CGFloat { min(600, screenFrame.width) }
    var windowHeight: CGFloat { 400 }
    var expandedWidth: CGFloat { min(520, windowWidth - 60) }
    var expandedHeight: CGFloat { 316 }
    var compactSide: CGFloat { 78 }

    /// Where the window sits in screen (global, bottom-left origin) coordinates.
    var windowFrame: CGRect {
        CGRect(x: screenFrame.midX - windowWidth / 2,
               y: screenFrame.maxY - windowHeight,
               width: windowWidth, height: windowHeight)
    }
}

// MARK: - Island geometry

enum IslandPresentation: Equatable {
    case dormant
    case compact
    case expanded
}

struct IslandLayout: Equatable {
    var width: CGFloat
    var height: CGFloat
    var topRadius: CGFloat
    var bottomRadius: CGFloat
}

extension AppModel {
    func layout(for p: IslandPresentation) -> IslandLayout {
        switch p {
        case .dormant:
            return IslandLayout(width: metrics.notchWidth, height: metrics.notchHeight,
                                topRadius: 8, bottomRadius: 15)
        case .compact:
            return IslandLayout(width: metrics.notchWidth + metrics.compactSide * 2,
                                height: metrics.notchHeight, topRadius: 10, bottomRadius: 19)
        case .expanded:
            // The completion card is much shorter than the normal expanded page.
            let height = transientText == nil ? metrics.expandedHeight : 168
            return IslandLayout(width: metrics.expandedWidth, height: height,
                                topRadius: 20, bottomRadius: 28)
        }
    }

    var windowWidth: CGFloat { metrics.windowWidth }
    var windowHeight: CGFloat { metrics.windowHeight }

    /// A point-in-shape approximation in screen coordinates (bottom-left origin).
    func contains(screenPoint p: CGPoint) -> Bool {
        let l = layout()
        let left = metrics.screenFrame.midX - l.width / 2
        let top = metrics.screenFrame.maxY
        return p.x >= left && p.x <= left + l.width && p.y <= top && p.y >= top - l.height
    }
}

// MARK: - Motion

/// Every timing value in the app comes from here. Starting values are tuned in the phase-0 motion spike.
enum Motion {
    /// The island opening: a quick, slightly bouncy spring (equivalent to ~response 0.34, damping 0.82).
    static let open = Animation.snappy(duration: 0.32, extraBounce: 0.08)
    /// Retracting is faster and has no bounce.
    static let close = Animation.smooth(duration: 0.24)
    /// Content follows the shape, never leads it.
    static let contentIn = Animation.easeOut(duration: 0.16).delay(0.05)
    static let contentOut = Animation.easeIn(duration: 0.10)
    /// Small, tactile confirmations (checkbox, numeric counter).
    static let tick = Animation.snappy(duration: 0.18, extraBounce: 0.15)
    static let gentle = Animation.easeInOut(duration: 0.18)

    /// The reduced-motion substitute: a short fade only.
    static let reduced = Animation.easeInOut(duration: 0.12)
}

// MARK: - Palette

enum Palette {
    static let accent = Color(red: 0.482, green: 0.886, blue: 0.757)
    static let text = Color(red: 0.933, green: 0.957, blue: 0.980)
    static let secondary = Color(red: 0.62, green: 0.68, blue: 0.76)
    static let faint = Color.white.opacity(0.10)
    static let hairline = Color.white.opacity(0.13)
    static let rowHover = Color.white.opacity(0.06)
    static let panel = Color(red: 0.075, green: 0.09, blue: 0.115)
}
