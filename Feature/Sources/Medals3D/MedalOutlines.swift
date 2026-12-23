import CoreText
import SwiftUI
import UIKit

/// The flat outlines a medal is raised from. The medal has a radius of 0.5 and y points up.
enum MedalOutlines {
    // MARK: Rounds

    static func disc(_ radius: CGFloat) -> Path {
        circle(radius, clockwise: false)
    }

    /// - Parameter radius: The middle of the band.
    static func ring(_ radius: CGFloat, width: CGFloat) -> Path {
        var path = circle(radius + width / 2, clockwise: false)
        path.addPath(circle(radius - width / 2, clockwise: true))
        return path
    }

    /// A coin edge: shallow waves all the way round.
    static func reeded(_ radius: CGFloat, teeth: Int, depth: CGFloat) -> Path {
        closed(steps: teeth * 6) { angle in
            radius - depth * (0.5 - 0.5 * cos(angle * CGFloat(teeth)))
        }
    }

    /// Drawn as a polygon fine enough to read as round when it fills the screen. A hole has to
    /// run the other way from the shape around it.
    private static func circle(_ radius: CGFloat, clockwise: Bool) -> Path {
        closed(steps: radius > 0.1 ? 180 : 48, clockwise: clockwise) { _ in radius }
    }

    private static func closed(steps: Int, clockwise: Bool = false, radius: (CGFloat) -> CGFloat) -> Path {
        var path = Path()
        path.addLines((0..<steps).map { step in
            let angle = CGFloat(step) / CGFloat(steps) * 2 * .pi * (clockwise ? -1 : 1)
            return CGPoint(x: cos(angle) * radius(angle), y: sin(angle) * radius(angle))
        })
        path.closeSubpath()
        return path
    }

    // MARK: Emblems

    /// Centred on the origin, about 0.1 tall. No two pieces overlap.
    static func emblem(_ emblem: MedalDesign.Emblem) -> Path {
        var path = Path()
        func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, corner: CGFloat = 0.005) {
            path.addRoundedRect(
                in: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height),
                cornerSize: CGSize(width: corner, height: corner)
            )
        }
        func piece(_ outline: Path, x: CGFloat = 0, y: CGFloat = 0) {
            path.addPath(outline, transform: CGAffineTransform(translationX: x, y: y))
        }

        switch emblem {
        case .barbell:
            bar(0, 0, 0.158, 0.018)
            for side in [CGFloat(-1), 1] {
                bar(side * 0.1, 0, 0.030, 0.115)
                bar(side * 0.134, 0, 0.024, 0.085)
                bar(side * 0.161, 0, 0.018, 0.05)
            }
        case .star:
            path.addLines((0..<10).map { point in
                let angle = CGFloat(point) / 10 * 2 * .pi + .pi / 2
                let radius: CGFloat = point.isMultiple(of: 2) ? 0.07 : 0.03
                return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            })
            path.closeSubpath()
        case .plate:
            piece(ring(0.056, width: 0.018))
            piece(ring(0.024, width: 0.018))
        case .stack:
            bar(0, 0.036, 0.075, 0.024)
            bar(0, 0, 0.12, 0.024)
            bar(0, -0.036, 0.165, 0.024)
        case .chevrons:
            for y in [CGFloat(-0.038), 0.002, 0.042] {
                path.addLines([
                    CGPoint(x: -0.06, y: y - 0.022), CGPoint(x: -0.06, y: y - 0.002), CGPoint(x: 0, y: y + 0.03),
                    CGPoint(x: 0.06, y: y - 0.002), CGPoint(x: 0.06, y: y - 0.022), CGPoint(x: 0, y: y + 0.01),
                ].reversed())
                path.closeSubpath()
            }
        case .stopwatch:
            piece(ring(0.045, width: 0.014), y: -0.01)
            bar(0, 0.053, 0.032, 0.014)
            bar(0, 0.004, 0.011, 0.034)
        case .route:
            piece(ring(0.017, width: 0.012), x: -0.095)
            piece(disc(0.022), x: 0.095)
            for x in [CGFloat(-0.045), 0, 0.045] { bar(x, 0, 0.026, 0.013) }
        case .flame:
            path.move(to: CGPoint(x: 0, y: -0.062))
            path.addCurve(
                to: CGPoint(x: 0.048, y: -0.012), control1: CGPoint(x: 0.030, y: -0.062), control2: CGPoint(x: 0.048, y: -0.042)
            )
            path.addCurve(
                to: CGPoint(x: 0.024, y: 0.032), control1: CGPoint(x: 0.048, y: 0.010), control2: CGPoint(x: 0.034, y: 0.018)
            )
            path.addCurve(
                to: CGPoint(x: 0.012, y: 0.008), control1: CGPoint(x: 0.024, y: 0.020), control2: CGPoint(x: 0.020, y: 0.010)
            )
            path.addCurve(
                to: CGPoint(x: -0.010, y: 0.070), control1: CGPoint(x: 0.018, y: 0.034), control2: CGPoint(x: 0.010, y: 0.056)
            )
            path.addCurve(
                to: CGPoint(x: -0.048, y: -0.012), control1: CGPoint(x: -0.008, y: 0.036), control2: CGPoint(x: -0.048, y: 0.022)
            )
            path.addCurve(
                to: CGPoint(x: 0, y: -0.062), control1: CGPoint(x: -0.048, y: -0.042), control2: CGPoint(x: -0.030, y: -0.062)
            )
            path.closeSubpath()
        }
        return path
    }

    // MARK: Lettering

    /// One centred line whose baseline is at `y`, no wider than `maxWidth`.
    static func line(_ text: String, size: CGFloat, maxWidth: CGFloat, y: CGFloat) -> Relief {
        let glyphs = Glyphs(text)
        let scale = min(size, maxWidth / max(glyphs.width, 0.001))
        var relief = Relief()
        for glyph in glyphs.all {
            relief.add(
                glyph.outline,
                transform: CGAffineTransform(translationX: (glyph.x - glyphs.width / 2) * scale, y: y).scaledBy(x: scale, y: scale)
            )
        }
        return relief
    }

    enum Side { case top, bottom }

    /// Letters set round a circle, reading left to right along the top or the bottom.
    ///
    /// - Parameters:
    ///   - radius: The middle of the letters, measured on capitals.
    ///   - maxAngle: How far round the text may run, in radians.
    static func arc(
        _ text: String, size: CGFloat, minimumSize: CGFloat, radius: CGFloat, maxAngle: CGFloat, side: Side
    ) -> Relief {
        let tracking: CGFloat = 0.12
        func length(_ glyphs: Glyphs) -> CGFloat { glyphs.width + tracking * CGFloat(max(glyphs.count - 1, 0)) }

        var glyphs = Glyphs(text)
        var kept = text
        while kept.count > 1, length(glyphs) * minimumSize > maxAngle * radius {
            kept = kept.dropLast().trimmingCharacters(in: .whitespaces)
            glyphs = Glyphs(kept + "…")
        }
        let total = length(glyphs)
        let scale = min(size, maxAngle * radius / max(total, 0.001))
        let halfCapital = scale * 0.352

        var relief = Relief()
        for glyph in glyphs.all {
            let middle = (glyph.x + glyph.width / 2 + tracking * CGFloat(glyph.index) - total / 2) * scale
            let angle = middle / radius
            let turn = side == .top ? -angle : angle
            let baseline = side == .top ? radius - halfCapital : -radius - halfCapital
            relief.add(
                glyph.outline,
                transform: CGAffineTransform(rotationAngle: turn)
                    .translatedBy(x: -glyph.width / 2 * scale, y: baseline)
                    .scaledBy(x: scale, y: scale)
            )
        }
        return relief
    }

    /// Letter outlines at a size of 1.
    private struct Glyphs {
        struct Glyph {
            let outline: Relief
            let index: Int
            let x: CGFloat
            let width: CGFloat
        }

        /// Only the letters with something to draw: spaces and emoji are left out.
        let all: [Glyph]
        let count: Int
        let width: CGFloat

        init(_ text: String) {
            // Laid out large and scaled down, because spacing is rounded at tiny sizes.
            let layout: CGFloat = 100
            let font = UIFont.systemFont(ofSize: layout, weight: .bold)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
            var found: [Glyph] = []
            var index = 0
            for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
                let count = CTRunGetGlyphCount(run)
                var ids = [CGGlyph](repeating: 0, count: count)
                var positions = [CGPoint](repeating: .zero, count: count)
                var advances = [CGSize](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRange(), &ids)
                CTRunGetPositions(run, CFRange(), &positions)
                CTRunGetAdvances(run, CFRange(), &advances)
                // Letters the font lacks come from another one, so each run is asked for its own.
                let attributes = CTRunGetAttributes(run) as NSDictionary
                let runFont = (attributes[kCTFontAttributeName] as? UIFont) ?? font
                for item in 0..<count {
                    var shrink = CGAffineTransform(scaleX: 1 / layout, y: 1 / layout)
                    let outline = CTFontCreatePathForGlyph(runFont as CTFont, ids[item], &shrink).map { Relief($0) }
                    if let outline, !outline.isEmpty {
                        found.append(
                            Glyph(outline: outline, index: index, x: positions[item].x / layout, width: advances[item].width / layout)
                        )
                    }
                    index += 1
                }
            }
            all = found
            count = index
            width = CTLineGetTypographicBounds(line, nil, nil, nil) / layout
        }
    }
}
