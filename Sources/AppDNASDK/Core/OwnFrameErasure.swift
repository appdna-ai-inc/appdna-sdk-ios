import SwiftUI

/// Builds a view in a stack frame of its own and erases it to `AnyView`.
///
/// A Debug (-Onone) build keeps a stack slot for every temporary a function creates, for the whole call. A builder
/// that switches over many view types (one arm per block, section or question type) therefore pays for EVERY arm's
/// view at once, and nested builders add their frames together on the main thread, which on a device is 1 MB.
/// Routing each arm through this keeps the arm's view in the closure's frame, alive only while that arm runs; the
/// switch itself holds an `AnyView` per arm. Release (-O) builds are unaffected either way.
///
/// What is drawn does not change: the view is the same, erased to `AnyView` where the switch already returned one,
/// or where a type that never changes for a given section or question gets the same identity through `AnyView`.
@inline(never)
func erasedInOwnFrame<V: View>(_ make: () -> V) -> AnyView { AnyView(make()) }
