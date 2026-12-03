import Foundation
import Observation
import SentrySwift

/// Session Replay consent. Errors and tracing run regardless; only replay
/// recording depends on the user's choice.
/// https://docs.sentry.io/platforms/apple/guides/ios/session-replay/#manual-control
@MainActor
@Observable
final class ReplayConsent {
    enum Choice: String { case unknown, granted, denied }

    private static let key = "replayConsent"

    private(set) var choice: Choice =
        Choice(rawValue: UserDefaults.standard.string(forKey: ReplayConsent.key) ?? "") ?? .unknown

    /// Call once after SentrySDK.start, on every launch.
    func applyStoredChoice() {
        if choice == .granted { SentrySDK.replay.start() }
    }

    func grant() {
        set(.granted)
        SentrySDK.replay.start()
    }

    func deny() {
        set(.denied)
        SentrySDK.replay.stop()
    }

    /// Passed to the checkout WebView so its JS SDK follows the same choice.
    var webValue: String { choice == .granted ? "granted" : "denied" }

    private func set(_ new: Choice) {
        choice = new
        UserDefaults.standard.set(new.rawValue, forKey: Self.key)
    }
}
