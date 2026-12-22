import Foundation
import simd

/// Monotonic logical clock with deterministic participant tie-breaking.
///
/// Matches Apple's conflict-resolution pattern from *Implementing SharePlay for
/// immersive spaces in visionOS*: when two participants edit concurrently,
/// higher `count` wins, and equal counts break ties deterministically by `participantID`.
public struct UpdateStamp: Codable, Hashable, Comparable, Sendable {
    public var count: UInt64
    public var participantID: UUID

    public static let zero = UpdateStamp(
        count: 0,
        participantID: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    )

    public init(count: UInt64, participantID: UUID) {
        self.count = count
        self.participantID = participantID
    }

    public func next(by participantID: UUID) -> UpdateStamp {
        UpdateStamp(count: count + 1, participantID: participantID)
    }

    public static func < (lhs: UpdateStamp, rhs: UpdateStamp) -> Bool {
        if lhs.count != rhs.count {
            return lhs.count < rhs.count
        }
        return lhs.participantID.uuidString < rhs.participantID.uuidString
    }
}

/// Palette of synchronized colors for the shared 3D orb in the immersive space.
public enum SharedColor: String, CaseIterable, Codable, Hashable, Sendable {
    case cyan
    case indigo
    case mint
    case orange
    case pink

    public var displayName: String {
        switch self {
        case .cyan: "Cyan"
        case .indigo: "Indigo"
        case .mint: "Mint"
        case .orange: "Orange"
        case .pink: "Pink"
        }
    }

    public func next() -> SharedColor {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self) else { return .cyan }
        return all[(index + 1) % all.count]
    }
}

/// Codable snapshot of a 3D transform in the shared coordinate space.
public struct PoseSnapshot: Codable, Equatable, Sendable {
    public var position: SIMD3<Float>
    public var orientationVector: SIMD4<Float>

    public static let defaultOrb = PoseSnapshot(
        position: SIMD3<Float>(0, 1.35, -1.5),
        orientation: simd_quatf(angle: 0, axis: SIMD3<Float>(0, 1, 0))
    )

    public init(position: SIMD3<Float>, orientation: simd_quatf) {
        self.position = position
        self.orientationVector = orientation.vector
    }

    public var orientation: simd_quatf {
        let q = simd_quatf(vector: orientationVector)
        return q.length > 0 ? q.normalized : simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    }
}

/// Synchronized state of the shared interactive object inside the immersive space.
public struct SharedObjectState: Codable, Equatable, Sendable {
    public var color: SharedColor
    public var colorStamp: UpdateStamp
    public var pose: PoseSnapshot
    public var poseStamp: UpdateStamp

    public init(
        color: SharedColor = .cyan,
        colorStamp: UpdateStamp = .zero,
        pose: PoseSnapshot = .defaultOrb,
        poseStamp: UpdateStamp = .zero
    ) {
        self.color = color
        self.colorStamp = colorStamp
        self.pose = pose
        self.poseStamp = poseStamp
    }

    @discardableResult
    public mutating func applyColor(_ message: UpdateColorMessage) -> Bool {
        guard message.stamp > colorStamp else { return false }
        color = message.color
        colorStamp = message.stamp
        return true
    }

    @discardableResult
    public mutating func applyTransform(_ message: UpdateTransformMessage) -> Bool {
        guard message.stamp > poseStamp else { return false }
        pose = message.pose
        poseStamp = message.stamp
        return true
    }

    @discardableResult
    public mutating func applyCatchup(_ snapshot: CatchupSnapshotMessage) -> Bool {
        var didChange = false
        if snapshot.state.colorStamp > colorStamp {
            color = snapshot.state.color
            colorStamp = snapshot.state.colorStamp
            didChange = true
        }
        if snapshot.state.poseStamp > poseStamp {
            pose = snapshot.state.pose
            poseStamp = snapshot.state.poseStamp
            didChange = true
        }
        return didChange
    }
}

/// Sent over reliable `GroupSessionMessenger` when a participant taps the shared orb.
public struct UpdateColorMessage: Codable, Equatable, Sendable {
    public let color: SharedColor
    public let stamp: UpdateStamp

    public init(color: SharedColor, stamp: UpdateStamp) {
        self.color = color
        self.stamp = stamp
    }
}

/// Sent over unreliable `GroupSessionMessenger` while dragging (`ManipulationComponent`),
/// and once over reliable delivery on release to guarantee convergence.
public struct UpdateTransformMessage: Codable, Equatable, Sendable {
    public let pose: PoseSnapshot
    public let stamp: UpdateStamp

    public init(pose: PoseSnapshot, stamp: UpdateStamp) {
        self.pose = pose
        self.stamp = stamp
    }
}

/// Sent via `.only(newParticipants)` so late joiners converge immediately.
public struct CatchupSnapshotMessage: Codable, Equatable, Sendable {
    public let state: SharedObjectState

    public init(state: SharedObjectState) {
        self.state = state
    }
}
