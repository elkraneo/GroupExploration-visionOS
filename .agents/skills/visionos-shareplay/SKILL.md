---
name: visionos-shareplay
description: >-
  visionOS 26/27 SharePlay (GroupActivities) shared immersive experience checklist,
  Swift 6 compiler traps, API decision matrix, and HIG guardrails. Use before
  designing, implementing, reviewing, or debugging any visionOS SharePlay,
  GroupActivity, GroupSession, SystemCoordinator, SpatialTemplate, nearby sharing,
  or shared ImmersiveSpace code.
---

# visionOS SharePlay & Shared Immersive Experiences (visionOS 26/27, Swift 6)

This skill is the anti-whack-a-mole checklist for visionOS SharePlay. Do **not** guess APIs from memory — verify against the compiled reference starter template and the active SDK's `.swiftinterface` files.

- **Compiled reference starter template**: `https://github.com/elkraneo/GroupExploration-visionOS`
- **Live SDK verification**: Check exact declarations in the active `XRSimulator*.sdk` / `XROS*.sdk` before writing code:
  - `GroupActivities.framework/Modules/GroupActivities.swiftmodule/*.swiftinterface`
  - `_GroupActivities_SwiftUI.framework/Modules/_GroupActivities_SwiftUI.swiftmodule/*.swiftinterface`
  - `_GroupActivities_UIKit.framework/Modules/_GroupActivities_UIKit.swiftmodule/*.swiftinterface`

---

## 1. Mandatory Setup Checklist (The Whack-a-Mole Traps)

1. **Entitlement**: Add the **Group Activities** capability (`com.apple.developer.group-session = true`) on the app target. Never commit a personal `DEVELOPMENT_TEAM` in reusable templates.
2. **Swift 6 + `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`**:
   - Declare your activity as `nonisolated struct MyActivity: GroupActivity, Transferable, Sendable`. Without `nonisolated`, `GroupActivity` gets a `@MainActor`-isolated conformance and fails in Swift 6 when calling `activate()`.
   - Use `@concurrent` when calling `activity.activate()` directly.
   - `GroupSession` is still non-`Sendable` in visionOS 27.3 SDK; use `@preconcurrency import GroupActivities` where `await session.systemCoordinator` is accessed.
   - `GroupSession.$state` and `$activeParticipants` are still `@Combine.Published` (no Observation/AsyncSequence replacement in SDK 27.3). Under `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`, `.values` requires `import Combine`.
3. **Share Window Menu Donation (Nearby + FaceTime)**:
   - Conform `GroupActivity` to `Transferable` (the framework synthesizes `transferRepresentation` automatically — no boilerplate needed unless exporting from another model).
   - Include a `ShareLink(item: MyActivity(), preview: SharePreview(...))` in your main window (visible in the toolbar when idle, plus `.hidden()` in `.background` if the toolbar swaps when active). **Without donation, visionOS defaults to plain screen mirroring in the Share Window menu instead of SharePlay.**
4. **Single-Window Scene & Multi-Scene Association**:
   - Prefer visionOS 26's single-instance `Window("Title", id: "main")` over `WindowGroup` for the primary shared window. `WindowGroup` + `UIApplicationSupportsMultipleScenes = true` lets users open duplicate windows that spawn duplicate `.sessions()` loops and fight over primary association.
   - `groupActivityAssociation(_:)` is a **`View` modifier** (visionOS 26+), **not** a `Scene` modifier, and `GroupActivityAssociationKind` only has `.primary(_ identifier: String)` (or `nil` — `.sharing` does not exist).
   - `handlesExternalEvents(preferring:allowing:)` is **not deprecated**; use it alongside `metadata.sceneAssociationBehavior = .default` for activation conditions, and `.groupActivityAssociation(.primary(...))` to designate/switch the active primary shared window.
   - Attach an idempotent `observeGroupSessions()` `.task` to `ImmersiveSpace` as well as `Window`, or closing the launcher window while immersed will drop incoming SharePlay sessions.
5. **Race-Free `GroupSession` Lifecycle**:
   - Guard against actor re-entrancy across `await session.systemCoordinator` using a `pendingSessionID` check (`guard !Task.isCancelled, pendingSessionID == session.id else { return }`) before mutating state or calling `session.join()`.
   - Set `config.supportsGroupImmersiveSpace = true` on `SystemCoordinator.Configuration` **before** `session.join()` (required for shared coordinate space and spatial Personas in an `ImmersiveSpace`).
   - Do **not** hardcode small `contentExtent(...)` overrides unless you specifically need to override the system's intrinsic window-size distance calculation.
   - Start session observers with **`Task.immediate`** (not deferred `Task`) **before** `session.join()` so rapid initial emissions aren't missed, and guard every task with `guard let self, self.groupSession?.id == session.id else { return }`.
   - Always observe `session.$state.values` and tear down references/tasks on `.invalidated`, and cancel child tasks in `defer` when the outer `observeGroupSessions()` task is cancelled.
   - Expose both **Leave Session** (`session.leave()`) and **End for Everyone** (`session.end()`), clearly labeled.

---

## 2. Synchronization Primitive Decision Matrix

Pick the simplest mechanism that fits the data:

| Use Case | API | Notes |
|---|---|---|
| Discrete state (taps, turns, score, final object drop) | `GroupSessionMessenger(session:, deliveryMode: .reliable)` | Include a monotonic logical clock + participant ID tie-breaker (`UpdateStamp`) so concurrent edits converge deterministically. |
| High-frequency continuous transforms (`ManipulationComponent` drag) | `GroupSessionMessenger(session:, deliveryMode: .unreliable)` | Throttle (~30 Hz) during drag + send one `.reliable` commit on `ManipulationEvents.WillEnd`. Ignore remote updates while locally manipulating. |
| Late-joiner catch-up | Diff `session.$activeParticipants.values` | Send current state snapshot with `messenger.send(snapshot, to: .only(newParticipants))`. |
| Photos, audio, large files (up to 100 MB) | `GroupSessionJournal(session:)` | End-to-end encrypted, automatic late-joiner attachment delivery. |
| Synchronized video/audio playback | `AVPlayer.playbackCoordinator.coordinateWithSession(session)` | Handled by AVFoundation; use `VideoPlayerComponent` in RealityKit if showing spatial Personas alongside custom video. |
| Synchronized timelines / animations (non-AV) | `AVDelegatingPlaybackCoordinator` | Shares AVFoundation's clock sync for custom timelines. |
| Board / tabletop experiences | `TabletopKit` | Built-in SharePlay sync, seats, and gestures. |
| Anchoring to real-world objects (nearby Vision Pro only) | `WorldAnchor(originFromAnchorTransform:sharedWithNearbyParticipants: true)` | Observe `WorldTrackingProvider.worldAnchorSharingAvailability`. ARKit does **not** share world anchors with remote FaceTime peers — still sync via `GroupSessionMessenger`. Outside FaceTime, `SharedCoordinateSpaceProvider` requires `com.apple.developer.arkit.shared-coordinate-space.allow`. |

---

## 3. Spatial & HIG Guardrails

- **Participant-local HUD in a shared `ImmersiveSpace`**: SharePlay moves the immersive space origin to the shared center. Read `@Environment(\.immersiveSpaceDisplacement)` and apply `immersiveSpaceDisplacement.inverse` to participant-local HUD entities (`ViewAttachmentComponent`) so private UI stays in front of each user.
- **Nearby vs. FaceTime participants**:
  - Separate local vs. remote counts (`participant.id != session.localParticipant.id`); check `participant.isNearbyWithLocalParticipant`.
  - Use `SystemCoordinator.ParticipantState.pose` (snapshot, updated on template/recenter) rather than `seat.pose` when placing content near a participant, because SharePlay cannot move physically nearby people into seats.
  - Observe remote participant states with Swift `Observations { coordinator.remoteParticipantStates }` (visionOS 26+).
- **Opt-in immersion transitions**: Observe `coordinator.groupImmersionStyle`, and offer an opt-in prompt rather than forcibly yanking mid-task users into or out of an `ImmersiveSpace`. Use an explicit 4-state transition enum (`closed`, `opening`, `open`, `dismissing`) and settle `.closed` after `await dismissImmersiveSpace()` so Digital Crown dismissal cannot wedge UI state.
- **Custom `SpatialTemplate` rules** (HIG Sept 2026):
  - Predefine all **5** spatial Persona seats up front in balanced fill order (center outward).
  - Keep seats **>= 1.0 m apart** (closer triggers contact-photo fallback).
  - Keep `SpatialTemplateRole` independent of seat availability so non-spatial / nearby participants can still take roles.
- **UI**: Use the `shareplay` SF Symbol, clear distinct VoiceOver labels for Start vs. Manage SharePlay, and prefer starting from a window before entering an immersive space.

---

## 4. Official Apple Sources

- *Implementing SharePlay for immersive spaces in visionOS* (`/documentation/visionos/implementing-shareplay-for-immersive-spaces-in-visionos`)
- *Building a guessing game for visionOS* (`/documentation/groupactivities/building-a-guessing-game-for-visionos`)
- *Configure your visionOS app for sharing with people nearby* (`/documentation/groupactivities/configure-your-app-for-sharing-with-people-nearby`)
- *Adding spatial Persona support to an activity* (`/documentation/groupactivities/adding-spatial-persona-support-to-an-activity`)
- *Presenting SharePlay activities from your app's UI* (`/documentation/groupactivities/promoting-shareplay-activities-from-your-apps-ui`)
- *HIG: SharePlay* (`/design/human-interface-guidelines/shareplay`)
- WWDC25 318 (*Share visionOS experiences with nearby people*), WWDC24 10201 (*Customize spatial Persona templates*), Meet with Apple 221 (*Build shared experiences for visionOS*)
