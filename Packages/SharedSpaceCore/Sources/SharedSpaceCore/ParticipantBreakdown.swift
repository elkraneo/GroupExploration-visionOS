import Foundation

/// Unambiguous participant breakdown separating the local participant from
/// nearby (same-room Vision Pro) and remote (FaceTime) participants.
public struct ParticipantBreakdown: Equatable, Sendable {
    public struct Entry: Hashable, Sendable {
        public let id: UUID
        public let isNearbyWithLocalParticipant: Bool

        public init(id: UUID, isNearbyWithLocalParticipant: Bool) {
            self.id = id
            self.isNearbyWithLocalParticipant = isNearbyWithLocalParticipant
        }
    }

    public let totalCount: Int
    public let nearbyOthersCount: Int
    public let remoteOthersCount: Int

    public static let empty = ParticipantBreakdown(
        totalCount: 0,
        nearbyOthersCount: 0,
        remoteOthersCount: 0
    )

    public init(totalCount: Int, nearbyOthersCount: Int, remoteOthersCount: Int) {
        self.totalCount = totalCount
        self.nearbyOthersCount = nearbyOthersCount
        self.remoteOthersCount = remoteOthersCount
    }

    public init(participants: Set<Entry>, localParticipantID: UUID) {
        self.totalCount = participants.count
        var nearby = 0
        var remote = 0
        for participant in participants where participant.id != localParticipantID {
            if participant.isNearbyWithLocalParticipant {
                nearby += 1
            } else {
                remote += 1
            }
        }
        self.nearbyOthersCount = nearby
        self.remoteOthersCount = remote
    }

    public var otherParticipantsCount: Int {
        nearbyOthersCount + remoteOthersCount
    }

    /// Returns the IDs of remote participants who joined since `previous`, excluding `localParticipantID`.
    public static func newlyJoinedParticipantIDs(
        previous: Set<UUID>,
        current: Set<UUID>,
        localParticipantID: UUID
    ) -> Set<UUID> {
        current
            .subtracting(previous)
            .subtracting([localParticipantID])
    }
}
