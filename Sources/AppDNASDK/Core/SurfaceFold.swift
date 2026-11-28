// SurfaceFold.swift
//
// KEEP BUTTONS OUT OF THE CREASE OF A HALF-OPEN FOLDING PHONE (#1720, SPEC-531 §5.6).
//
// A two-screen iPhone that is partially open (the "book" pose) reports its fold as a reserved
// region of kind `division`. Apple's guidance is to keep interactive elements out of it; scrollable
// content may cross it. A centred column on the inner display in landscape runs straight across
// that crease, pinned CTA included, so while a vertical fold is active:
//
//   - a COLUMN surface moves to the wider side of the fold (padding only, so no view changes
//     identity and nothing typed, picked or scrolled is lost);
//   - a SPLIT surface puts its two panes on either side of the fold, the gap on the crease;
//   - a card (the modal message) moves to the wider side too.
//
// A horizontal fold (the phone held as a laptop) is left alone: the pinned zone already sits in
// the bottom half, and the content above it scrolls.
//
// 🔴 THE API IS READ THROUGH THE OBJECTIVE-C RUNTIME, NOT TYPED. `UIView.reservedRegions(kind:)`
// exists only in the iOS 27.1 SDK. The SDK is compiled inside the host app, by whatever Xcode the
// customer has, and no `#if compiler(...)` value separates the 27.0 SDK (no API, same Swift) from
// 27.1 — a typed call would break every host on Xcode 27.0. The selectors are the public ones
// (`reservedRegionsOfKind:`, `+[UIViewReservedRegionKind divisionRegionKind]`), looked up with
// `responds(to:)`, so below iOS 27.1 this reads "no fold" and changes nothing.
//
// © 2026 AppDNA AI, Inc.

import SwiftUI
import UIKit

/// An active vertical fold, as an x range in the coordinate space of the view that measured it.
struct SurfaceFold: Equatable {
    let minX: CGFloat
    let maxX: CGFloat
    var width: CGFloat { maxX - minX }
}

enum SurfaceFoldReader {
    /// Tests only: fold frames in WINDOW coordinates, standing in for the system's (a fold cannot be
    /// produced in a package test). Nil reads the real API.
    static var testWindowFrames: [CGRect]?

    private static let regionsSelector = NSSelectorFromString("reservedRegionsOfKind:")
    private static let divisionSelector = NSSelectorFromString("divisionRegionKind")

    /// The `division` kind object, or nil below iOS 27.1.
    private static var divisionKind: AnyObject? {
        guard let cls = NSClassFromString("UIViewReservedRegionKind") as AnyObject?,
              cls.responds(to: divisionSelector) else { return nil }
        return cls.perform(divisionSelector)?.takeUnretainedValue()
    }

    /// The frames of the ACTIVE division regions in `view`'s coordinate space (the query's default
    /// leaves inactive regions out; `isActive` is checked as well).
    static func divisionFrames(in view: UIView) -> [CGRect] {
        if let windowFrames = testWindowFrames {
            return windowFrames.map { view.convert($0, from: nil) }
        }
        guard let kind = divisionKind, view.responds(to: regionsSelector),
              let raw = view.perform(regionsSelector, with: kind)?.takeUnretainedValue() as? [NSObject] else { return [] }
        return raw.compactMap { region in
            if let active = region.value(forKey: "active") as? Bool, !active { return nil }
            return (region.value(forKey: "frame") as? NSValue)?.cgRectValue
        }
    }

    /// The vertical fold crossing `bounds`, if any: taller than wide, and strictly inside.
    static func verticalFold(in view: UIView) -> SurfaceFold? {
        fold(from: divisionFrames(in: view), bounds: view.bounds)
    }

    /// Pure, so the rule is testable without a folding device.
    static func fold(from frames: [CGRect], bounds: CGRect) -> SurfaceFold? {
        guard let f = frames.first(where: { $0.height > $0.width && $0.minX > bounds.minX && $0.maxX < bounds.maxX }) else {
            return nil
        }
        return SurfaceFold(minX: f.minX - bounds.minX, maxX: f.maxX - bounds.minX)
    }
}

/// Where a column-shaped surface goes when a fold crosses `width`: the padding that puts it on the
/// wider side (the trailing side on a tie, where a split keeps its CTA).
enum SurfaceFoldPlacement {
    static func padding(width: CGFloat, fold: SurfaceFold?) -> (leading: CGFloat, trailing: CGFloat) {
        guard let fold, width > 0 else { return (0, 0) }
        let left = fold.minX
        let right = width - fold.maxX
        return right >= left ? (fold.maxX, 0) : (0, width - fold.minX)
    }
}

private struct AppDNASurfaceFoldKey: EnvironmentKey {
    static let defaultValue: SurfaceFold? = nil
}

extension EnvironmentValues {
    /// An active vertical fold, in the split container's coordinate space (set only while splitting).
    var appdnaSurfaceFold: SurfaceFold? {
        get { self[AppDNASurfaceFoldKey.self] }
        set { self[AppDNASurfaceFoldKey.self] = newValue }
    }
}

/**
 Reports the active vertical fold of the space it is laid out in. Re-read when UIKit lays the view
 out or its traits change (a fold is a resize and trait change of the scene), and twice a second
 while it is on screen, because a partial fold can move the crease without resizing anything.
 */
struct SurfaceFoldProbe: UIViewRepresentable {
    let onChange: (SurfaceFold?) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
        view.refresh()
    }

    final class ProbeView: UIView {
        var onChange: ((SurfaceFold?) -> Void)?
        private var last: SurfaceFold?
        private var reported = false
        private var timer: Timer?
        /// The reserved-region API exists (iOS 27.1+); without it nothing is polled.
        private static let canFold = NSClassFromString("UIViewReservedRegionKind") != nil

        override func layoutSubviews() {
            super.layoutSubviews()
            refresh()
        }

        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            refresh()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            timer?.invalidate()
            timer = nil
            guard window != nil, Self.canFold else { return }
            let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.refresh() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
            refresh()
        }

        func refresh() {
            guard window != nil, bounds.width > 0 else { return }
            let fold = SurfaceFoldReader.verticalFold(in: self)
            guard !reported || fold != last else { return }
            reported = true
            last = fold
            Log.info("Surface fold: \(fold.map { "x \(Int($0.minX))–\(Int($0.maxX)) of \(Int(bounds.width))" } ?? "none")")
            let report = onChange
            DispatchQueue.main.async { report?(fold) }
        }

        deinit { timer?.invalidate() }
    }
}

/// Moves a card-shaped surface (a modal message) to the wider side of an active vertical fold.
struct SurfaceFoldAvoidance: ViewModifier {
    @State private var fold: SurfaceFold?
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        let pad = SurfaceFoldPlacement.padding(width: width, fold: fold)
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.leading, pad.leading)
            .padding(.trailing, pad.trailing)
            .background(
                GeometryReader { geo in
                    SurfaceFoldProbe { fold = $0 }
                        .onAppear { width = geo.size.width }
                        .onChange(of: geo.size.width) { width = $0 }
                }
                .allowsHitTesting(false)
            )
    }
}

extension View {
    /// See `SurfaceFoldAvoidance`.
    func appdnaFoldAvoiding() -> some View { modifier(SurfaceFoldAvoidance()) }
}
