import SwiftUI

/// The single continuous surface that grows out of the notch.
///
/// Shape and corner radii are animatable, so the same view morphs between the hardware-notch
/// silhouette and the expanded island — it is never swapped for a second card.
///
/// The quadratic-corner construction is adapted from DynamicNotchKit's NotchShape
/// (MIT © Kai Azim — https://github.com/MrKai77/DynamicNotchKit).
struct IslandShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let rTop = max(0, min(topRadius, rect.width / 2, rect.height / 2))
        let rBottom = max(0, min(bottomRadius, rect.width / 2, max(0, rect.height / 2 - rTop)))
        let x0 = rect.minX, x1 = rect.maxX, y0 = rect.minY, y1 = rect.maxY

        p.move(to: CGPoint(x: x0, y: y0))
        p.addQuadCurve(to: CGPoint(x: x0 + rTop, y: y0 + rTop),
                       control: CGPoint(x: x0 + rTop, y: y0))
        p.addLine(to: CGPoint(x: x0 + rTop, y: y1 - rBottom))
        p.addQuadCurve(to: CGPoint(x: x0 + rTop + rBottom, y: y1),
                       control: CGPoint(x: x0 + rTop, y: y1))
        p.addLine(to: CGPoint(x: x1 - rTop - rBottom, y: y1))
        p.addQuadCurve(to: CGPoint(x: x1 - rTop, y: y1 - rBottom),
                       control: CGPoint(x: x1 - rTop, y: y1))
        p.addLine(to: CGPoint(x: x1 - rTop, y: y0 + rTop))
        p.addQuadCurve(to: CGPoint(x: x1, y: y0),
                       control: CGPoint(x: x1 - rTop, y: y0))
        p.closeSubpath()
        return p
    }
}
