//
//  SharePlayManager.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

// Combine is required strictly to bridge Apple's `@Combine.Published`
// `GroupSession.$state` and `$activeParticipants` via `.values` under
// MemberImportVisibility (no Observation/AsyncSequence API exists on
// GroupSession in visionOS 27.3).
import Combine
@preconcurrency import GroupActivities
import OSLog
import SwiftUI

/// Manages the active SharePlay `GroupSession`, `SystemCoordinator`, and
/// spatial/nearby participant state on visionOS.
@MainActor
@Observable
final class SharePlayManager {
    enum SessionState: Equatable {
        case idle
        case waiting
        case joined
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.reality2713.GroupExploration",
        category: "SharePlay"
    )

    private(set) var groupSession: GroupSession<GroupExplorationActivity>?
    private(set) var sessionState: SessionState = .idle
    private(set) var activeParticipants: Set<Participant> = []
    private(set) var isSpatial = false
    var lastErrorMessage: String?

    var isPresentingError: Bool {
        get { lastErrorMessage != nil }
        set {
            if !newValue {
                lastErrorMessage = nil
            }
        }
    }

    private var sessionTasks: [Task<Void, Never>] = []

    var isSessionActive: Bool {
        groupSession != nil
    }

    var nearbyParticipantCount: Int {
        guard let localID = groupSession?.localParticipant.id else { return 0 }
        return activeParticipants.count { participant in
            participant.id != localID && participant.isNearbyWithLocalParticipant
        }
    }

    var remoteParticipantCount: Int {
        guard let localID = groupSession?.localParticipant.id else { return 0 }
        return activeParticipants.count { participant in
            participant.id != localID && !participant.isNearbyWithLocalParticipant
        }
    }

    /// Starts SharePlay directly when eligible (FaceTime or nearby sharing) or
    /// prompts the system sharing sheet on visionOS.
    func startSharePlay() async {
        lastErrorMessage = nil
        do {
            let activated = try await Self.activateActivity()
            if !activated {
                Self.logger.info("Activity activation did not create a local session.")
            }
        } catch {
            Self.logger.error("Failed to activate SharePlay activity: \(error.localizedDescription)")
            lastErrorMessage = error.localizedDescription
        }
    }

    @concurrent
    private static func activateActivity() async throws -> Bool {
        try await GroupExplorationActivity().activate()
    }

    /// Continuously observes incoming SharePlay sessions until the enclosing task is cancelled.
    func observeGroupSessions(
        onGroupImmersionChange: @escaping @MainActor (Bool) async -> Void
    ) async {
        for await session in GroupExplorationActivity.sessions() {
            await configureForSession(session, onGroupImmersionChange: onGroupImmersionChange)
        }
    }

    func configureForSession(
        _ session: GroupSession<GroupExplorationActivity>,
        onGroupImmersionChange: @escaping @MainActor (Bool) async -> Void
    ) async {
        tearDownCurrentSessionTasks()

        groupSession = session
        sessionState = .waiting
        activeParticipants = session.activeParticipants
        lastErrorMessage = nil

        if let coordinator = await session.systemCoordinator {
            var config = SystemCoordinator.Configuration()
            config.spatialTemplatePreference = .sideBySide.contentExtent(200)
            config.supportsGroupImmersiveSpace = true
            coordinator.configuration = config

            isSpatial = coordinator.localParticipantState.isSpatial

            sessionTasks.append(Task { [weak self] in
                for await state in coordinator.localParticipantStates {
                    self?.isSpatial = state.isSpatial
                }
            })

            sessionTasks.append(Task {
                for await immersionStyle in coordinator.groupImmersionStyle {
                    await onGroupImmersionChange(immersionStyle != nil)
                }
            })
        }

        sessionTasks.append(Task { [weak self] in
            for await participants in session.$activeParticipants.values {
                self?.activeParticipants = participants
            }
        })

        sessionTasks.append(Task { [weak self] in
            for await state in session.$state.values {
                guard let self, self.groupSession?.id == session.id else { return }
                switch state {
                case .waiting:
                    self.sessionState = .waiting
                case .joined:
                    self.sessionState = .joined
                case .invalidated(let reason):
                    Self.logger.info("SharePlay session invalidated: \(reason.localizedDescription)")
                    self.resetSessionState()
                    return
                @unknown default:
                    break
                }
            }
        })

        session.join()
        Self.logger.info("Configured and joined SharePlay session \(session.id)")
    }

    /// Leaves the active SharePlay session for the local participant only.
    func leaveSession() {
        guard let session = groupSession else { return }
        Self.logger.info("Leaving SharePlay session \(session.id)")
        session.leave()
        resetSessionState()
    }

    /// Ends the active SharePlay session for all participants.
    func endSession() {
        guard let session = groupSession else { return }
        Self.logger.info("Ending SharePlay session \(session.id) for everyone")
        session.end()
        resetSessionState()
    }

    private func resetSessionState() {
        tearDownCurrentSessionTasks()
        groupSession = nil
        sessionState = .idle
        activeParticipants = []
        isSpatial = false
    }

    private func tearDownCurrentSessionTasks() {
        for task in sessionTasks {
            task.cancel()
        }
        sessionTasks.removeAll()
    }
}
