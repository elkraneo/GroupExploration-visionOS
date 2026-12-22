import Foundation

/// Explicit finite state machine for a visionOS `ImmersiveSpace`.
///
/// Separating `.opening` and `.dismissing` prevents premature button label flips
/// and eliminates deadlocks when the space is closed externally (e.g. Digital Crown).
public enum ImmersiveTransitionState: Equatable, Sendable {
    case closed
    case opening
    case open
    case dismissing

    public var isTransitioning: Bool {
        self == .opening || self == .dismissing
    }

    public var isOpenOrOpening: Bool {
        self == .open || self == .opening
    }

    public var buttonTitle: String {
        switch self {
        case .closed:
            "Show Immersive Space"
        case .opening:
            "Opening Immersive Space…"
        case .open:
            "Hide Immersive Space"
        case .dismissing:
            "Closing Immersive Space…"
        }
    }

    public mutating func beginOpening() -> Bool {
        guard self == .closed else { return false }
        self = .opening
        return true
    }

    public mutating func finishOpening(succeeded: Bool) {
        if succeeded {
            self = .open
        } else if self == .opening {
            self = .closed
        }
    }

    public mutating func beginDismissing() -> Bool {
        guard self == .open else { return false }
        self = .dismissing
        return true
    }

    public mutating func finishDismissing() {
        self = .closed
    }

    public mutating func didAppear() {
        self = .open
    }

    public mutating func didDisappear() {
        self = .closed
    }
}
