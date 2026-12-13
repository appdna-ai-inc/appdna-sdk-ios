import Foundation

/// The package's test files this target also compiles find their StoreKit catalogue through `Bundle.module`, which only a
/// Swift package has. Here the catalogue ships in the host app.
extension Bundle {
    static var module: Bundle { .main }
}
