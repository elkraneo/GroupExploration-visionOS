import Foundation
import Testing
import simd
@testable import SharedSpaceCore

@Suite("SharedSpaceCore")
struct SharedSpaceCoreTests {

    // MARK: - UpdateStamp & Conflict Resolution

    @Test("Higher logical count always wins")
    func higherCountWins() {
        let a = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let b = UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")!

        let older = UpdateStamp(count: 1, participantID: b)
        let newer = UpdateStamp(count: 2, participantID: a)

        #expect(newer > older)
        #expect(!(older > newer))
    }

    @Test("Equal counts break ties deterministically by participant ID")
    func equalCountTieBreak() {
        let lower = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let higher = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        let stampA = UpdateStamp(count: 5, participantID: lower)
        let stampB = UpdateStamp(count: 5, participantID: higher)

        #expect(stampB > stampA)
    }

    // MARK: - SharedObjectState Merging & Codable

    @Test("Stale color and transform updates are rejected while newer updates apply")
    func sharedObjectStateMerge() throws {
        let p1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let p2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        var state = SharedObjectState()

        let colorV2 = UpdateColorMessage(color: .orange, stamp: UpdateStamp(count: 2, participantID: p2))
        let colorV1 = UpdateColorMessage(color: .pink, stamp: UpdateStamp(count: 1, participantID: p1))

        #expect(state.applyColor(colorV2) == true)
        #expect(state.color == .orange)
        #expect(state.applyColor(colorV1) == false)
        #expect(state.color == .orange)

        let movedPose = PoseSnapshot(
            position: SIMD3<Float>(0.5, 1.4, -1.2),
            orientation: simd_quatf(angle: .pi / 4, axis: SIMD3<Float>(0, 1, 0))
        )
        let transformV3 = UpdateTransformMessage(pose: movedPose, stamp: UpdateStamp(count: 3, participantID: p1))
        #expect(state.applyTransform(transformV3) == true)
        #expect(state.pose == movedPose)

        // Codable round-trip for catch-up snapshot
        let encoded = try JSONEncoder().encode(CatchupSnapshotMessage(state: state))
        let decoded = try JSONDecoder().decode(CatchupSnapshotMessage.self, from: encoded)
        var lateJoiner = SharedObjectState()
        #expect(lateJoiner.applyCatchup(decoded) == true)
        #expect(lateJoiner == state)
    }

    // MARK: - ParticipantBreakdown

    @Test("Participant breakdown separates local, nearby, and remote participants")
    func participantBreakdownCounts() {
        let local = UUID()
        let nearby = UUID()
        let remote = UUID()

        let entries: Set<ParticipantBreakdown.Entry> = [
            .init(id: local, isNearbyWithLocalParticipant: true),
            .init(id: nearby, isNearbyWithLocalParticipant: true),
            .init(id: remote, isNearbyWithLocalParticipant: false),
        ]

        let breakdown = ParticipantBreakdown(participants: entries, localParticipantID: local)
        #expect(breakdown.totalCount == 3)
        #expect(breakdown.otherParticipantsCount == 2)
        #expect(breakdown.nearbyOthersCount == 1)
        #expect(breakdown.remoteOthersCount == 1)
    }

    @Test("Late-joiner diff excludes local participant and already-seen peers")
    func lateJoinerDiff() {
        let local = UUID()
        let existing = UUID()
        let newcomer = UUID()

        let joined = ParticipantBreakdown.newlyJoinedParticipantIDs(
            previous: [existing],
            current: [local, existing, newcomer],
            localParticipantID: local
        )
        #expect(joined == [newcomer])
    }

    // MARK: - ImmersiveTransitionState

    @Test("Immersive transition state never deadlocks and exposes distinct labels")
    func immersiveStateMachine() {
        var state: ImmersiveTransitionState = .closed
        #expect(state.buttonTitle == "Show Immersive Space")

        #expect(state.beginOpening() == true)
        #expect(state == .opening)
        #expect(state.isTransitioning == true)
        #expect(state.buttonTitle == "Opening Immersive Space…")
        #expect(state.beginOpening() == false)

        state.finishOpening(succeeded: false)
        #expect(state == .closed)

        #expect(state.beginOpening() == true)
        state.finishOpening(succeeded: true)
        #expect(state == .open)
        #expect(state.buttonTitle == "Hide Immersive Space")

        #expect(state.beginDismissing() == true)
        #expect(state == .dismissing)
        #expect(state.buttonTitle == "Closing Immersive Space…")

        // Even if onDisappear didn't fire, finishDismissing recovers cleanly
        state.finishDismissing()
        #expect(state == .closed)
    }

    // MARK: - Custom SpatialTemplate HIG Invariants

    @Test("Gallery spatial template satisfies visionOS HIG (5+ unroled seats, >= 1.0m apart)")
    func spatialSeatInvariants() {
        let seats = SpatialSeatSpec.gallerySeats
        let unroledSeats = seats.filter { $0.role == nil }
        #expect(unroledSeats.count >= 5)

        for i in seats.indices {
            for j in seats.indices where j > i {
                let d = seats[i].distance(to: seats[j])
                #expect(d >= 1.0, "Seats \(i) and \(j) are only \(d)m apart (< 1.0m HIG minimum)")
            }
        }
    }
}
