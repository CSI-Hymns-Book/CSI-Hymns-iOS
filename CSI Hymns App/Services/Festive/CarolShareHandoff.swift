import Foundation
import Observation

/// A shared carol link that was opened and is waiting for the Carols screen to show it.
/// Held in memory only and dropped once handled.
@MainActor
@Observable
final class CarolShareHandoff {
    static let shared = CarolShareHandoff()

    private(set) var pending: CarolShareTarget?
    /// Goes up each time a shared link is opened, so the same link can be opened twice.
    private(set) var openRequest = 0

    private init() {}

    /// Takes the link if it is a shared carol link; returns false for any other link.
    @discardableResult
    func handle(url: URL) -> Bool {
        guard let target = CarolShareLink.parse(url) else { return false }
        pending = target
        openRequest += 1
        return true
    }

    func handled() {
        pending = nil
    }
}
