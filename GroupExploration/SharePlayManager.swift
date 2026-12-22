//
//  SharePlayManager.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

// Approved apple-baseline escape hatch: `GroupSession.$state` and
// `$activeParticipants` are `@Combine.Published` in visionOS 27.3 SDK with no
// Observation/AsyncSequence alternative; `MemberImportVisibility` requires
// `import Combine` strictly for `.values` bridging.
import Combine
@preconcurrency import GroupActivities
import Observation
import OSLog
import SharedSpaceCore
import Spatial
import SwiftUI

/// Coordinates SharePlay session lifecycle, `SystemCoordinator` spatial templates,
/// reliable/unreliable `GroupSessionMessenger` state sync, late-joiner catch-up,
/// and nearby/spatial participant observation on visionOS 26+.
@MainActor
@Observable
final class SharePlayManager {
    enum SessionState: Equatable {
        case idle
        case waiting
        case joined
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.example.GroupExploration",
        category: "SharePlay"
    )

    // MARK: - Observable Session State

    private(set) var groupSession: GroupSession<GroupExplorationActivity>?
    private(set) var sessionState: SessionState = .idle
    private(set) var participants: ParticipantBreakdown = .empty
    private(set) var isSpatial = false
    private(set) var localPose: Pose3D?
    private(set) var remoteSpatialCount = 0
    private(set) var isActivating = false
    private(set) var isPresenter = false

    /// Non-nil when another participant changed the group immersion state so the UI
    /// can offer a HIG-compliant opt-in transition instead of yanking mid-task users.
    private(set) var groupImmersiveSpaceRequested: Bool?

    var selectedTemplate: TemplatePreset = .sideBySide {
        didSet {
            guard selectedTemplate != oldValue else { return }
            applyTemplatePreference(selectedTemplate)
        }
    }
    private(set) var sharedObject = SharedObjectState()
    var lastErrorMessage: String?

    var isPresentingError: Bool {
        get { lastErrorMessage != nil }
        set {
            if !newValue {
                lastErrorMessage = nil
            }
        }
    }

    var isSessionActive: Bool {
        groupSession != nil
    }

    // MARK: - Private Coordination Handles

    private var systemCoordinator: SystemCoordinator?
    private var reliableMessenger: GroupSessionMessenger?
    private var unreliableMessenger: GroupSessionMessenger?
    private var sessionTasks: [Task<Void, Never>] = []
    private var pendingSessionID: UUID?
    private var isObservingSessions = false
    private var lastTransformBroadcastTime: ContinuousClock.Instant = .now - .seconds(1)
    private let localFallbackID = UUID()

    private var localParticipantID: UUID {
        groupSession?.localParticipant.id ?? localFallbackID
    }

    // MARK: - Activation & Session Discovery

    /// Directly activates the activity (starts immediately in FaceTime/nearby sharing,
    /// or displays the visionOS sharing sheet otherwise).
    func startSharePlay() async {
        guard !isActivating, !isSessionActive else { return }
        isActivating = true
        lastErrorMessage = nil
        defer { isActivating = false }

        do {
            let activated = try await Self.activateActivity()
            if !activated {
                Self.logger.info("Activity activation did not create a local session.")
            }
        } catch is CancellationError {
            Self.logger.debug("SharePlay activation cancelled.")
        } catch {
            Self.logger.error("Failed to activate SharePlay activity: \(error.localizedDescription)")
            lastErrorMessage = error.localizedDescription
        }
    }

    @concurrent
    private static func activateActivity() async throws -> Bool {
        try await GroupExplorationActivity().activate()
    }

    /// Observes incoming `GroupSession` instances idempotently.
    /// Safe to attach to both `Window` and `ImmersiveSpace` `.task` modifiers so
    /// closing the launcher window while immersed never drops incoming sessions.
    func observeGroupSessions() async {
        guard !isObservingSessions else { return }
        isObservingSessions = true
        defer {
            isObservingSessions = false
            tearDownCurrentSessionTasks()
        }

        for await session in GroupExplorationActivity.sessions() {
            await configureForSession(session)
        }
    }

    // MARK: - Session Configuration (Task.immediate before session.join())

    func configureForSession(_ session: GroupSession<GroupExplorationActivity>) async {
        tearDownCurrentSessionTasks()
        pendingSessionID = session.id

        // Suspend before mutating observable state so Leave/End or a newer session
        // cannot race with `await session.systemCoordinator`.
        let coordinator = await session.systemCoordinator
        guard !Task.isCancelled, pendingSessionID == session.id else {
            Self.logger.debug("Discarded superseded or cancelled session \(session.id)")
            return
        }

        groupSession = session
        systemCoordinator = coordinator
        sessionState = Self.mapSessionState(session.state)
        lastErrorMessage = nil
        isPresenter = false
        groupImmersiveSpaceRequested = nil

        let reliable = GroupSessionMessenger(session: session, deliveryMode: .reliable)
        let unreliable = GroupSessionMessenger(session: session, deliveryMode: .unreliable)
        reliableMessenger = reliable
        unreliableMessenger = unreliable

        if let coordinator {
            var config = SystemCoordinator.Configuration()
            config.spatialTemplatePreference = selectedTemplate.preference
            config.supportsGroupImmersiveSpace = true
            coordinator.configuration = config

            isSpatial = coordinator.localParticipantState.isSpatial
            localPose = coordinator.localParticipantState.pose
            remoteSpatialCount = coordinator.remoteParticipantStates.values.count { $0.isSpatial }

            // Start observers with Task.immediate BEFORE session.join() so initial
            // emissions are never missed.
            sessionTasks.append(Task.immediate(name: "localParticipantStates") { [weak self] in
                for await state in coordinator.localParticipantStates {
                    guard let self, self.groupSession?.id == session.id else { return }
                    self.isSpatial = state.isSpatial
                    self.localPose = state.pose
                }
            })

            sessionTasks.append(Task.immediate(name: "remoteParticipantStates") { [weak self] in
                let stream = Observations { coordinator.remoteParticipantStates }
                for await states in stream {
                    guard let self, self.groupSession?.id == session.id else { return }
                    self.remoteSpatialCount = states.values.count { $0.isSpatial }
                }
            })

            sessionTasks.append(Task.immediate(name: "groupImmersionStyle") { [weak self] in
                for await immersionStyle in coordinator.groupImmersionStyle {
                    guard let self, self.groupSession?.id == session.id else { return }
                    self.groupImmersiveSpaceRequested = (immersionStyle != nil)
                }
            })
        }

        sessionTasks.append(Task.immediate(name: "activeParticipants") { [weak self] in
            var previousParticipantIDs = Set<UUID>()
            for await activeSet in session.$activeParticipants.values {
                guard let self, self.groupSession?.id == session.id else { return }

                let currentIDs = Set(activeSet.map(\.id))
                let entries = Set(activeSet.map {
                    ParticipantBreakdown.Entry(
                        id: $0.id,
                        isNearbyWithLocalParticipant: $0.isNearbyWithLocalParticipant
                    )
                })
                self.participants = ParticipantBreakdown(
                    participants: entries,
                    localParticipantID: session.localParticipant.id
                )

                // Send catch-up snapshot to late joiners so their 3D scene converges immediately.
                let newlyJoinedIDs = ParticipantBreakdown.newlyJoinedParticipantIDs(
                    previous: previousParticipantIDs,
                    current: currentIDs,
                    localParticipantID: session.localParticipant.id
                )
                previousParticipantIDs = currentIDs

                if !newlyJoinedIDs.isEmpty {
                    let recipients = activeSet.filter { newlyJoinedIDs.contains($0.id) }
                    if !recipients.isEmpty {
                        await self.sendCatchup(to: recipients)
                    }
                }
            }
        })

        sessionTasks.append(Task.immediate(name: "sessionState") { [weak self] in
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

        sessionTasks.append(Task.immediate(name: "colorMessages") { [weak self] in
            for await (message, _) in reliable.messages(of: UpdateColorMessage.self) {
                guard let self, self.groupSession?.id == session.id else { return }
                self.sharedObject.applyColor(message)
            }
        })

        sessionTasks.append(Task.immediate(name: "catchupMessages") { [weak self] in
            for await (snapshot, _) in reliable.messages(of: CatchupSnapshotMessage.self) {
                guard let self, self.groupSession?.id == session.id else { return }
                self.sharedObject.applyCatchup(snapshot)
            }
        })

        sessionTasks.append(Task.immediate(name: "unreliableTransformMessages") { [weak self] in
            for await (message, _) in unreliable.messages(of: UpdateTransformMessage.self) {
                guard let self, self.groupSession?.id == session.id else { return }
                self.sharedObject.applyTransform(message)
            }
        })

        sessionTasks.append(Task.immediate(name: "reliableTransformMessages") { [weak self] in
            for await (message, _) in reliable.messages(of: UpdateTransformMessage.self) {
                guard let self, self.groupSession?.id == session.id else { return }
                self.sharedObject.applyTransform(message)
            }
        })

        session.join()
        Self.logger.info("Configured and joined SharePlay session \(session.id)")
    }

    // MARK: - Spatial Template & Roles

    private func applyTemplatePreference(_ preset: TemplatePreset) {
        guard let coordinator = systemCoordinator else { return }
        coordinator.configuration.spatialTemplatePreference = preset.preference
        if preset != .customGallery, isPresenter {
            coordinator.resignRole()
            isPresenter = false
        }
    }

    func togglePresenterRole() {
        guard let coordinator = systemCoordinator, selectedTemplate == .customGallery else { return }
        if isPresenter {
            coordinator.resignRole()
            isPresenter = false
        } else {
            coordinator.assignRole(ExplorationRole.presenter)
            isPresenter = true
        }
    }

    func clearGroupImmersionPrompt() {
        groupImmersiveSpaceRequested = nil
    }

    // MARK: - Shared 3D State Synchronization

    func cycleOrbColor() {
        let nextColor = sharedObject.color.next()
        let stamp = sharedObject.colorStamp.next(by: localParticipantID)
        let message = UpdateColorMessage(color: nextColor, stamp: stamp)
        sharedObject.applyColor(message)

        guard let messenger = reliableMessenger else { return }
        Task {
            do {
                try await messenger.send(message)
            } catch {
                Self.logger.error("Failed to send color update: \(error.localizedDescription)")
            }
        }
    }

    func syncOrbTransform(_ pose: PoseSnapshot, isFinal: Bool) {
        let now = ContinuousClock.now
        if !isFinal, now - lastTransformBroadcastTime < .milliseconds(33) {
            return
        }
        lastTransformBroadcastTime = now

        let stamp = sharedObject.poseStamp.next(by: localParticipantID)
        let message = UpdateTransformMessage(pose: pose, stamp: stamp)
        sharedObject.applyTransform(message)

        let messenger = isFinal ? reliableMessenger : unreliableMessenger
        guard let messenger else { return }
        Task {
            do {
                try await messenger.send(message)
            } catch {
                Self.logger.debug("Transform send failed (isFinal=\(isFinal)): \(error.localizedDescription)")
            }
        }
    }

    private func sendCatchup(to participants: Set<Participant>) async {
        guard let messenger = reliableMessenger else { return }
        let snapshot = CatchupSnapshotMessage(state: sharedObject)
        do {
            try await messenger.send(snapshot, to: .only(participants))
        } catch {
            Self.logger.error("Failed to send catch-up snapshot: \(error.localizedDescription)")
        }
    }

    // MARK: - Session Teardown

    /// Leaves the active SharePlay session for the local participant only.
    func leaveSession() {
        pendingSessionID = nil
        guard let session = groupSession else { return }
        Self.logger.info("Leaving SharePlay session \(session.id)")
        session.leave()
        resetSessionState()
    }

    /// Ends the active SharePlay session for all participants.
    func endSession() {
        pendingSessionID = nil
        guard let session = groupSession else { return }
        Self.logger.info("Ending SharePlay session \(session.id) for everyone")
        session.end()
        resetSessionState()
    }

    private func resetSessionState() {
        tearDownCurrentSessionTasks()
        pendingSessionID = nil
        groupSession = nil
        systemCoordinator = nil
        reliableMessenger = nil
        unreliableMessenger = nil
        sessionState = .idle
        participants = .empty
        isSpatial = false
        localPose = nil
        remoteSpatialCount = 0
        isPresenter = false
        groupImmersiveSpaceRequested = nil
        lastErrorMessage = nil
    }

    private func tearDownCurrentSessionTasks() {
        for task in sessionTasks {
            task.cancel()
        }
        sessionTasks.removeAll()
    }

    private static func mapSessionState(
        _ state: GroupSession<GroupExplorationActivity>.State
    ) -> SessionState {
        switch state {
        case .waiting: .waiting
        case .joined: .joined
        case .invalidated: .idle
        @unknown default: .idle
        }
    }
}
