import Foundation

/// Turns Right Option presses and releases into recording actions.
///
/// - Hold, then release: record while held, then transcribe.
/// - Double-tap: keep recording hands-free; the next press stops and transcribes.
/// - Single quick tap: discarded.
struct KeyGesture {
    enum Action: Equatable { case none, start, stop, cancel, becomeHandsFree, scheduleTimeout(at: TimeInterval) }

    enum Phase: Equatable {
        case idle
        case holding(since: TimeInterval)
        case awaitingSecondTap(until: TimeInterval)
        case handsFree(ignoreRelease: Bool)
        case ignoringRelease
    }

    static let tapMax: TimeInterval = 0.3  // a press shorter than this is a tap
    static let doubleTapWindow: TimeInterval = 0.4  // max gap between the two taps

    private(set) var phase = Phase.idle

    mutating func press(at t: TimeInterval) -> Action {
        switch phase {
        case .idle:
            phase = .holding(since: t)
            return .start
        case .awaitingSecondTap:
            phase = .handsFree(ignoreRelease: true)
            return .becomeHandsFree
        case .handsFree(ignoreRelease: false):
            phase = .ignoringRelease
            return .stop
        case .holding, .handsFree, .ignoringRelease:
            return .none
        }
    }

    mutating func release(at t: TimeInterval) -> Action {
        switch phase {
        case .holding(let since) where t - since < Self.tapMax:
            phase = .awaitingSecondTap(until: t + Self.doubleTapWindow)
            return .scheduleTimeout(at: t + Self.doubleTapWindow)
        case .holding:
            phase = .idle
            return .stop
        case .handsFree(ignoreRelease: true):
            phase = .handsFree(ignoreRelease: false)
            return .none
        case .ignoringRelease:
            phase = .idle
            return .none
        case .idle, .awaitingSecondTap, .handsFree:
            return .none
        }
    }

    /// Called when the double-tap window closes. A lone tap is discarded.
    mutating func timeout(at t: TimeInterval) -> Action {
        guard case .awaitingSecondTap(let until) = phase, t >= until else { return .none }
        phase = .idle
        return .cancel
    }

    mutating func reset() { phase = .idle }
}
