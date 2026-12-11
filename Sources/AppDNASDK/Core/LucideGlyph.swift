import SwiftUI

/// One element of a Lucide icon, in its 24 x 24 box (`LucideGlyphs.nodes`, generated from the lucide-react package the
/// console draws with). Drawn as strokes, 2 wide with round caps and joins, as Lucide is.
enum LucideNode {
    case path(String)
    case circle(cx: Double, cy: Double, r: Double)
    case ellipse(cx: Double, cy: Double, rx: Double, ry: Double)
    case rect(x: Double, y: Double, width: Double, height: Double, rx: Double)
    case line(x1: Double, y1: Double, x2: Double, y2: Double)
    case poly(String, closed: Bool)
}

/// A Lucide icon's outline, scaled from its 24 x 24 box into the frame it is given.
struct LucideGlyphShape: Shape {
    let nodes: [LucideNode]

    func path(in rect: CGRect) -> Path {
        var p = Path()
        for node in nodes { Self.add(node, to: &p) }
        let s = min(rect.width, rect.height) / 24
        let t = CGAffineTransform(a: s, b: 0, c: 0, d: s,
                                  tx: rect.minX + (rect.width - 24 * s) / 2, ty: rect.minY + (rect.height - 24 * s) / 2)
        return p.applying(t)
    }

    static func add(_ node: LucideNode, to p: inout Path) {
        switch node {
        case .path(let d):
            SVGPathParser.append(d, to: &p)
        case let .circle(cx, cy, r):
            p.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
        case let .ellipse(cx, cy, rx, ry):
            p.addEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry))
        case let .rect(x, y, w, h, rx):
            let r = min(rx, min(w, h) / 2)
            p.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: r, height: r))
        case let .line(x1, y1, x2, y2):
            p.move(to: CGPoint(x: x1, y: y1))
            p.addLine(to: CGPoint(x: x2, y: y2))
        case let .poly(points, closed):
            let v = SVGPathParser.numbers(points)
            var i = 0
            while i + 1 < v.count {
                let pt = CGPoint(x: v[i], y: v[i + 1])
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                i += 2
            }
            if closed { p.closeSubpath() }
        }
    }
}

/// A Lucide icon drawn from its own vectors: strokes 2/24 of the size wide, round caps and joins, in the foreground colour.
struct LucideGlyphView: View {
    let nodes: [LucideNode]
    let size: CGFloat

    var body: some View {
        LucideGlyphShape(nodes: nodes)
            .stroke(style: StrokeStyle(lineWidth: size / 12, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

/// The SVG path data Lucide uses (M L H V C S Q T A Z, absolute and relative) appended to a SwiftUI `Path`.
enum SVGPathParser {

    /// Every number in a points / path string: signs, decimals without a leading 0, exponents, and numbers that run
    /// together (`0-.696`, `.5.5`).
    static func numbers(_ s: String) -> [CGFloat] {
        var out: [CGFloat] = []
        var scanner = Scanner(Array(s.utf8))
        while let n = scanner.number() { out.append(n) }
        return out
    }

    static func append(_ d: String, to path: inout Path) {
        var sc = Scanner(Array(d.utf8))
        var current = CGPoint.zero
        var start = CGPoint.zero
        var lastControl: CGPoint? = nil
        var lastQuad: CGPoint? = nil
        var command: UInt8 = 0
        while true {
            sc.skipSeparators()
            guard let c = sc.peek() else { break }
            if Scanner.isCommand(c) { command = c; sc.advance() } else if command == 0 { break }
            let rel = command >= 97 // lowercase
            let base = rel ? current : .zero
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: base.x + x, y: base.y + y) }
            switch command | 0x20 { // lowercased
            case 109: // m
                guard let x = sc.number(), let y = sc.number() else { return }
                current = pt(x, y); start = current; path.move(to: current)
                command = rel ? 108 : 76 // further pairs are line-tos
                lastControl = nil; lastQuad = nil
            case 108: // l
                guard let x = sc.number(), let y = sc.number() else { return }
                current = pt(x, y); path.addLine(to: current); lastControl = nil; lastQuad = nil
            case 104: // h
                guard let x = sc.number() else { return }
                current = CGPoint(x: rel ? current.x + x : x, y: current.y); path.addLine(to: current); lastControl = nil; lastQuad = nil
            case 118: // v
                guard let y = sc.number() else { return }
                current = CGPoint(x: current.x, y: rel ? current.y + y : y); path.addLine(to: current); lastControl = nil; lastQuad = nil
            case 99: // c
                guard let x1 = sc.number(), let y1 = sc.number(), let x2 = sc.number(), let y2 = sc.number(),
                      let x = sc.number(), let y = sc.number() else { return }
                let c2 = pt(x2, y2)
                current = pt(x, y); path.addCurve(to: current, control1: pt(x1, y1), control2: c2)
                lastControl = c2; lastQuad = nil
            case 115: // s
                guard let x2 = sc.number(), let y2 = sc.number(), let x = sc.number(), let y = sc.number() else { return }
                let c1 = lastControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let c2 = pt(x2, y2)
                current = pt(x, y); path.addCurve(to: current, control1: c1, control2: c2)
                lastControl = c2; lastQuad = nil
            case 113: // q
                guard let x1 = sc.number(), let y1 = sc.number(), let x = sc.number(), let y = sc.number() else { return }
                let c = pt(x1, y1)
                current = pt(x, y); path.addQuadCurve(to: current, control: c)
                lastQuad = c; lastControl = nil
            case 116: // t
                guard let x = sc.number(), let y = sc.number() else { return }
                let c = lastQuad.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                current = pt(x, y); path.addQuadCurve(to: current, control: c)
                lastQuad = c; lastControl = nil
            case 97: // a
                guard let rx = sc.number(), let ry = sc.number(), let rot = sc.number(),
                      let large = sc.flag(), let sweep = sc.flag(), let x = sc.number(), let y = sc.number() else { return }
                let end = pt(x, y)
                addArc(to: &path, from: current, to: end, rx: rx, ry: ry, rotation: rot, large: large, sweep: sweep)
                current = end; lastControl = nil; lastQuad = nil
            case 122: // z
                path.closeSubpath(); current = start; lastControl = nil; lastQuad = nil
                command = 0
            default:
                return
            }
        }
    }

    /// An SVG elliptical arc as cubic Béziers (endpoint to centre parameterisation, SVG 1.1 F.6.5).
    static func addArc(to path: inout Path, from p0: CGPoint, to p1: CGPoint, rx rxIn: CGFloat, ry ryIn: CGFloat,
                       rotation: CGFloat, large: Bool, sweep: Bool) {
        var rx = abs(rxIn), ry = abs(ryIn)
        if rx == 0 || ry == 0 || p0 == p1 { path.addLine(to: p1); return }
        let phi = rotation * .pi / 180
        let cosP = cos(phi), sinP = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1p = cosP * dx + sinP * dy
        let y1p = -sinP * dx + cosP * dy
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 { let s = sqrt(lambda); rx *= s; ry *= s }
        let num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
        let den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        var coef = den == 0 ? 0 : sqrt(max(0, num / den))
        if large == sweep { coef = -coef }
        let cxp = coef * rx * y1p / ry
        let cyp = -coef * ry * x1p / rx
        let cx = cosP * cxp - sinP * cyp + (p0.x + p1.x) / 2
        let cy = sinP * cxp + cosP * cyp + (p0.y + p1.y) / 2
        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
            return a
        }
        let theta1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
        var delta = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi } else if sweep && delta < 0 { delta += 2 * .pi }
        let segments = max(1, Int(ceil(abs(delta) / (.pi / 2))))
        let step = delta / CGFloat(segments)
        let k = 4 / 3 * tan(step / 4)
        var t = theta1
        func point(_ a: CGFloat) -> CGPoint {
            let x = rx * cos(a), y = ry * sin(a)
            return CGPoint(x: cx + cosP * x - sinP * y, y: cy + sinP * x + cosP * y)
        }
        func deriv(_ a: CGFloat) -> CGPoint {
            let x = -rx * sin(a), y = ry * cos(a)
            return CGPoint(x: cosP * x - sinP * y, y: sinP * x + cosP * y)
        }
        for i in 0..<segments {
            let a1 = t, a2 = t + step
            let s1 = point(a1), e = i == segments - 1 ? p1 : point(a2)
            let d1 = deriv(a1), d2 = deriv(a2)
            let c1 = CGPoint(x: s1.x + k * d1.x, y: s1.y + k * d1.y)
            let c2 = CGPoint(x: e.x - k * d2.x, y: e.y - k * d2.y)
            path.addCurve(to: e, control1: c1, control2: c2)
            t = a2
        }
    }

    /// A tiny byte scanner over path data.
    struct Scanner {
        let b: [UInt8]
        var i = 0
        init(_ b: [UInt8]) { self.b = b }

        static func isCommand(_ c: UInt8) -> Bool {
            switch c | 0x20 {
            case 109, 108, 104, 118, 99, 115, 113, 116, 97, 122: return true
            default: return false
            }
        }

        func peek() -> UInt8? { i < b.count ? b[i] : nil }
        mutating func advance() { i += 1 }

        mutating func skipSeparators() {
            while i < b.count, b[i] == 32 || b[i] == 44 || b[i] == 9 || b[i] == 10 || b[i] == 13 { i += 1 }
        }

        /// An arc flag: a single 0 or 1, which SVG lets run into the next number (`a1 1 0 011 1`).
        mutating func flag() -> Bool? {
            skipSeparators()
            guard i < b.count, b[i] == 48 || b[i] == 49 else { return nil }
            defer { i += 1 }
            return b[i] == 49
        }

        mutating func number() -> CGFloat? {
            skipSeparators()
            guard i < b.count else { return nil }
            let startIndex = i
            if b[i] == 43 || b[i] == 45 { i += 1 } // + -
            var sawDigit = false, sawDot = false
            while i < b.count {
                let c = b[i]
                if c >= 48 && c <= 57 { sawDigit = true; i += 1 }
                else if c == 46 && !sawDot { sawDot = true; i += 1 }
                else { break }
            }
            if sawDigit, i < b.count, b[i] == 101 || b[i] == 69 { // exponent
                var j = i + 1
                if j < b.count, b[j] == 43 || b[j] == 45 { j += 1 }
                if j < b.count, b[j] >= 48 && b[j] <= 57 {
                    i = j
                    while i < b.count, b[i] >= 48 && b[i] <= 57 { i += 1 }
                }
            }
            guard sawDigit, let s = String(bytes: b[startIndex..<i], encoding: .ascii), let v = Double(s) else {
                i = startIndex
                return nil
            }
            return CGFloat(v)
        }
    }
}
