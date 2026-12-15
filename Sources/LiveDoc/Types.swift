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
    var expandedHeight: CGFloat { 326 }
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

enum IslandPage: Equatable {
    case today
    case nowPlaying
    case calendar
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
            let height: CGFloat
            if transientText != nil { height = 180 }
            else if page == .nowPlaying || page == .calendar { height = 248 }
            else { height = metrics.expandedHeight }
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
    /// The island opening: a calm, slightly bouncy spring. Slowed from 0.32s after the first motion review.
    static let open = Animation.snappy(duration: 0.40, extraBounce: 0.08)
    /// Retracting stays a little quicker than opening, with no bounce.
    static let close = Animation.smooth(duration: 0.30)
    /// Content rides the same beat as the silhouette: no delayed second act. Hover is immediate,
    /// so by the time the shape has opened the content has already finished fading in.
    static let contentIn = Animation.easeOut(duration: 0.20)
    static let contentOut = Animation.easeIn(duration: 0.12)
    /// Small, tactile confirmations (checkbox, numeric counter).
    static let tick = Animation.snappy(duration: 0.18, extraBounce: 0.15)
    static let gentle = Animation.easeInOut(duration: 0.18)

    /// The reduced-motion substitute: a short fade only.
    static let reduced = Animation.easeInOut(duration: 0.12)
}

// MARK: - Palette

enum Palette {
    /// System accent (the user's chosen accent colour), not a custom brand tint.
    static let accent = Color.accentColor
    static let text = Color.primary
    static let secondary = Color.secondary
    static let faint = Color.primary.opacity(0.10)
    static let hairline = Color.primary.opacity(0.13)
    static let rowHover = Color.primary.opacity(0.06)
    static let panel = Color.primary.opacity(0.06)
}
