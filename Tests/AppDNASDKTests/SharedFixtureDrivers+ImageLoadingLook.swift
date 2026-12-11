import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {
    // resolve_image_loading_look REAL: `ImageLoadingLook.resolve`, what the image block draws for each load phase
    // (shimmer / static / clear / image), and the three numbers the shimmer is drawn with.
    func runImageLoadingLook(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_image_loading_look needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.objectValue, let phase = o["phase"]?.foundation as? String else {
                XCTFail("[\(f.id)] a case has no phase")
                return NSNull()
            }
            return ImageLoadingLook.resolve(phase: phase, reduceMotion: (o["reduce_motion"]?.foundation as? Bool) ?? false)
        }
        h.state["tokens"] = ImageLoadingLook.tokens
    }
}
