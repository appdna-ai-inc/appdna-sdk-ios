import UIKit

/**
 A hosted view, drawn once it has STOPPED CHANGING — not after a fixed pause.

 The pixel-equality harnesses (`PlanOrderRenderTests`, `PartialTextStyleRenderTests`, …) used to wait a
 fixed 0.8 s and draw. A paywall's close button fades in with `withAnimation` from `onAppear`, and
 SwiftUI drives that fade frame by frame in this process, so on a loaded machine the draw sometimes
 caught it part-way. Measured on Xcode 27.2 with one paywall drawn twice per pair: 2 of 4 pairs
 differed by 598 pixels, all inside the close button's 31-point square at the top-right corner; at a
 3 s settle 0 of 3 pairs differed. Two renders of the SAME document then compared unequal — the
 harness's own control failed — and a `"guarantee: 0 px"` ink reading appeared whenever the draw beat
 the button in.

 So the view is drawn every 0.3 s until three consecutive frames are byte-identical (or `timeout`
 passes, when the last frame is returned and the caller's assertion reports whatever it shows).
 THREE, not two: with two, the first pair drawn in a process still differed inside the close button's
 square in 1 of 8 light/dark pairs (the other 7 were identical), so one quiet interval is not proof the
 fade is over. A view with nothing animating settles after two extra frames.
 */
enum SettledRender {
    static func image(of view: UIView, size: CGSize, minimum: TimeInterval = 0.8, timeout: TimeInterval = 6) -> UIImage {
        RunLoop.current.run(until: Date().addingTimeInterval(minimum))
        let deadline = Date().addingTimeInterval(timeout)
        var previous = draw(view, size)
        var unchanged = 0
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            let next = draw(view, size)
            unchanged = sameBytes(next, previous) ? unchanged + 1 : 0
            previous = next
            if unchanged >= 2 { return next }
        }
        return previous
    }

    /// Byte-identical frames: the same test the PNG comparison made (PNG is lossless, so two frames encode to the same
    /// bytes exactly when their pixels are the same), without encoding two full-screen PNGs at 3x every 0.3 s.
    static func sameBytes(_ a: UIImage, _ b: UIImage) -> Bool {
        guard let ca = a.cgImage, let cb = b.cgImage else { return a.pngData() == b.pngData() }
        guard ca.width == cb.width, ca.height == cb.height, ca.bitsPerPixel == cb.bitsPerPixel,
              ca.bytesPerRow == cb.bytesPerRow, ca.bitmapInfo == cb.bitmapInfo,
              let da = ca.dataProvider?.data, let db = cb.dataProvider?.data else { return a.pngData() == b.pngData() }
        return (da as Data) == (db as Data)
    }

    private static func draw(_ view: UIView, _ size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { ctx in view.layer.render(in: ctx.cgContext) }
    }
}
