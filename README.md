# GroupExploration (visionOS Shared Immersive Starter Template)

A clean, compiling starter template for building **SharePlay (`GroupActivities`) shared immersive experiences** on visionOS 26+ (verified on Xcode 27.3 / visionOS 27.3 SDK, Swift 6.0).

Designed to solve the entire setup whack-a-mole up front: single-window donation, nearby + FaceTime sharing, Swift 6 concurrency traps, spatial Persona templates, reliable/unreliable 3D state sync, late-joiner catch-up, `ManipulationComponent` sync, `immersiveSpaceDisplacement` local HUDs, and HIG-compliant opt-in immersion transitions.

## What's Included

| Concern | Implementation | Why It Matters |
|---|---|---|
| **Activity & Share Window Menu Donation** | [GroupExplorationActivity.swift](GroupExploration/GroupExplorationActivity.swift) + `ShareLink` in [ContentView.swift](GroupExploration/ContentView.swift) | Conforming `nonisolated struct` to `GroupActivity, Transferable, Sendable` avoids Swift 6 `@MainActor` isolated-conformance errors and donates the activity to the visionOS Share Window menu (without donation, visionOS falls back to window mirroring). |
| **Single-Window + Immersive Scene Routing** | [GroupExplorationApp.swift](GroupExploration/GroupExplorationApp.swift) | Uses visionOS 26's single-instance `Window` (avoiding multi-window duplicate `sessions()` loops) with `handlesExternalEvents` + `.groupActivityAssociation(.primary("main-window"))`, plus an idempotent `.task` on `ImmersiveSpace` so closing the main window while immersed never drops incoming sessions. |
| **Race-Free Session Lifecycle** | [SharePlayManager.swift](GroupExploration/SharePlayManager.swift) | Guards against actor re-entrancy across `await session.systemCoordinator`, starts all observers with `Task.immediate` **before** `session.join()`, checks `groupSession?.id == session.id` on every task, and cleans up on `.invalidated` or task cancellation. |
| **Reliable + Unreliable 3D State Sync** | [SharedSceneState.swift](Packages/SharedSpaceCore/Sources/SharedSpaceCore/SharedSceneState.swift) + [SharePlayManager.swift](GroupExploration/SharePlayManager.swift) | Logical-clock conflict resolution (`UpdateStamp`), `.reliable` messaging for discrete taps & final transform commits, throttled `.unreliable` messaging for 6DOF `ManipulationComponent` drags, and automatic `.only(newParticipants)` catch-up snapshots for late joiners. |
| **Nearby + FaceTime Participants** | [ParticipantBreakdown.swift](Packages/SharedSpaceCore/Sources/SharedSpaceCore/ParticipantBreakdown.swift) + [SharePlayManager.swift](GroupExploration/SharePlayManager.swift) | Distinguishes same-room Vision Pro peers (`Participant.isNearbyWithLocalParticipant`), FaceTime peers, local spatial state (`localParticipantStates`), and remote spatial Personas (`Observations { coordinator.remoteParticipantStates }`). |
| **Spatial Templates & Roles** | [SpatialTemplates.swift](GroupExploration/SpatialTemplates.swift) + [SpatialSeatLayout.swift](Packages/SharedSpaceCore/Sources/SharedSpaceCore/SpatialSeatLayout.swift) | Switches live between `.sideBySide`, `.surround`, `.conversational`, and a custom 5-seat `ExplorationGalleryTemplate` (unit-tested for >= 1.0m seat spacing and balanced fill order per HIG). |
| **Participant-Local HUD in Shared Space** | [ImmersiveView.swift](GroupExploration/ImmersiveView.swift) | Applies `immersiveSpaceDisplacement.inverse` to a `ViewAttachmentComponent` HUD so each person keeps private controls in front of their own position even when SharePlay shifts the shared coordinate origin. |
| **Opt-In Group Immersion Transitions** | [ContentView.swift](GroupExploration/ContentView.swift) + [AppModel.swift](GroupExploration/AppModel.swift) | Observes `coordinator.groupImmersionStyle` and presents a non-intrusive opt-in banner instead of yanking mid-task users into/out of immersion (per Apple's SharePlay HIG), backed by a deadlock-free 4-state transition machine. |
| **Unit-Tested Pure Core** | [SharedSpaceCoreTests.swift](Packages/SharedSpaceCore/Tests/SharedSpaceCoreTests/SharedSpaceCoreTests.swift) | Swift Testing (`@Suite`, `@Test`, `#expect`) tests for conflict resolution, `Codable` round-trips, late-joiner diffing, state machine transitions, and HIG seat-spacing invariants. |

## Project Structure

```
GroupExploration/
├── GroupExplorationApp.swift          # Window + ImmersiveSpace scenes & groupActivityAssociation
├── GroupExplorationActivity.swift     # nonisolated GroupActivity + Transferable definition
├── AppModel.swift                     # Single source of truth for immersive transitions & SharePlay
├── SharePlayManager.swift             # GroupSession, SystemCoordinator, Messenger sync & catch-up
├── SpatialTemplates.swift             # System presets + custom SpatialTemplate & role support
├── ContentView.swift                  # Status card, opt-in banner, template picker, ShareLink toolbar
├── ToggleImmersiveSpaceButton.swift   # 4-state immersive space toggle button
├── ImmersiveView.swift                # Shared RealityView orb (ManipulationComponent) + local HUD
├── GroupExploration.entitlements      # com.apple.developer.group-session
├── Info.plist                         # Scene manifest
└── Assets.xcassets/                   # App icon & accent color placeholders
Packages/
├── SharedSpaceCore/                   # Pure Swift 6 sync logic + Swift Testing unit tests
└── RealityKitContent/                 # Clean SkyDome Immersive.usda scene
```

## Quick Start (Making It Yours)

1. Open `GroupExploration.xcodeproj` in Xcode 26/27+.
2. Select the `GroupExploration` target -> **Signing & Capabilities**:
   - Choose your **Team** (`DEVELOPMENT_TEAM` is intentionally blank in this template).
   - Change **Bundle Identifier** from `com.example.GroupExploration` to your own.
   - Verify the **Group Activities** capability (`com.apple.developer.group-session`) is present.
3. Update `GroupExplorationActivity.activityIdentifier` in [GroupExplorationActivity.swift](GroupExploration/GroupExplorationActivity.swift) to match your bundle ID prefix.
4. Run unit tests:
   ```sh
   swift test --package-path Packages/SharedSpaceCore
   ```
5. Build and run on two physical Apple Vision Pro devices (FaceTime or nearby sharing requires real hardware).

## Optional Extensions for Nearby Same-Room Experiences

- **Shared real-world anchors (`ARKit`)**: Initialize `WorldAnchor(originFromAnchorTransform: transform, sharedWithNearbyParticipants: true)` and observe `WorldTrackingProvider.worldAnchorSharingAvailability` when anchoring shared content to real-world surfaces for nearby participants (still mirror state via `GroupSessionMessenger` for remote FaceTime peers).
- **Large files / photos**: Use `GroupSessionJournal` (up to 100 MB, automatic late-joiner delivery) instead of `GroupSessionMessenger`.
- **Time-synced media / animations**: Use `AVPlaybackCoordinator.coordinateWithSession(_:)` or `AVDelegatingPlaybackCoordinator`.

## Official Apple References

- [Group Activities Framework](https://developer.apple.com/documentation/groupactivities)
- [Implementing SharePlay for immersive spaces in visionOS](https://developer.apple.com/documentation/visionos/implementing-shareplay-for-immersive-spaces-in-visionos)
- [Building a guessing game for visionOS](https://developer.apple.com/documentation/groupactivities/building-a-guessing-game-for-visionos)
- [Configure your visionOS app for sharing with people nearby](https://developer.apple.com/documentation/groupactivities/configure-your-app-for-sharing-with-people-nearby)
- [Adding spatial Persona support to an activity](https://developer.apple.com/documentation/groupactivities/adding-spatial-persona-support-to-an-activity)
- [Synchronizing data during a SharePlay activity](https://developer.apple.com/documentation/groupactivities/synchronizing-data-during-a-shareplay-activity)
- [`groupActivityAssociation(_:)`](https://developer.apple.com/documentation/swiftui/view/groupactivityassociation(_:))
- [`immersiveSpaceDisplacement`](https://developer.apple.com/documentation/swiftui/environmentvalues/immersivespacedisplacement)
- [`ManipulationComponent`](https://developer.apple.com/documentation/realitykit/manipulationcomponent)
- [Human Interface Guidelines — SharePlay](https://developer.apple.com/design/human-interface-guidelines/shareplay)
- [WWDC25 Session 318 — Share visionOS experiences with nearby people](https://developer.apple.com/videos/play/wwdc2025/318)
- [WWDC24 Session 10201 — Customize spatial Persona templates in SharePlay](https://developer.apple.com/videos/play/wwdc2024/10201)
- [Meet with Apple 221 — Build shared experiences for visionOS](https://developer.apple.com/videos/play/meet-with-apple/221)
