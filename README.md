# GroupExploration

A minimal SharePlay (`GroupActivities`) spatial experience reference for visionOS 26+ (verified on Xcode 27 / visionOS 27 SDK, Swift 6).

## What It Demonstrates

- **Activity Definition & Donation** ([GroupExplorationActivity.swift](GroupExploration/GroupExplorationActivity.swift)):
  - `nonisolated struct GroupExplorationActivity: GroupActivity, Transferable, Sendable`
  - Conforming to `Transferable` plus a hidden `ShareLink` in the window donates the activity to the visionOS **Share Window menu**, enabling both FaceTime SharePlay and nearby sharing instead of falling back to plain window mirroring.
- **Session & Coordinator Lifecycle** ([SharePlayManager.swift](GroupExploration/SharePlayManager.swift)):
  - Activates the activity in a `@concurrent` context (`GroupExplorationActivity().activate()`).
  - Observes `GroupExplorationActivity.sessions()` in structured SwiftUI `.task` concurrency.
  - Configures `SystemCoordinator.Configuration` with `.sideBySide.contentExtent(200)` and `supportsGroupImmersiveSpace = true` before calling `session.join()`.
  - Observes `session.$state.values` (cleaning up on `.invalidated`), `session.$activeParticipants.values` (distinguishing nearby vs. remote participants via `Participant.isNearbyWithLocalParticipant`), `coordinator.localParticipantStates` (`isSpatial`), and `coordinator.groupImmersionStyle` (synchronizing immersive space open/close transitions across participants).
  - Exposes both `leaveSession()` (local participant) and `endSession()` (everyone).
- **Multi-Scene Association** ([GroupExplorationApp.swift](GroupExploration/GroupExplorationApp.swift)):
  - Uses `handlesExternalEvents(preferring:allowing:)` alongside `metadata.sceneAssociationBehavior = .default` for scene activation conditions.
  - Uses visionOS 26's `.groupActivityAssociation(.primary("main-window"))` view modifier to explicitly mark the primary shared window.
- **Shared Immersive Space** ([ImmersiveView.swift](GroupExploration/ImmersiveView.swift)):
  - Loads the `Immersive` RealityKit scene from the local `RealityKitContent` package inside a progressive `ImmersiveSpace`.

## Requirements

- visionOS 26.0+ (built and verified with Xcode 27.3 / visionOS 27.3 SDK, Swift 6)
- Apple Developer account with the **Group Activities** capability (`com.apple.developer.group-session`)
- Physical Apple Vision Pro devices (FaceTime / nearby SharePlay testing requires hardware)

## Project Structure

```
GroupExploration/
├── GroupExplorationApp.swift          # WindowGroup + ImmersiveSpace scenes & activity association
├── GroupExplorationActivity.swift     # GroupActivity + Transferable definition
├── AppModel.swift                     # App-wide @Observable state
├── SharePlayManager.swift             # GroupSession + SystemCoordinator lifecycle
├── ContentView.swift                  # Status UI, SharePlay controls, ShareLink donation, session task
├── ToggleImmersiveSpaceButton.swift   # Open/dismiss progressive ImmersiveSpace
├── ImmersiveView.swift                # RealityView loading RealityKitContent
└── GroupExploration.entitlements      # com.apple.developer.group-session
Packages/
└── RealityKitContent/                 # Local Reality Composer Pro assets
```

## Official Apple References

- [Group Activities Framework](https://developer.apple.com/documentation/groupactivities)
- [Implementing SharePlay for immersive spaces in visionOS](https://developer.apple.com/documentation/visionos/implementing-shareplay-for-immersive-spaces-in-visionos)
- [Configure your visionOS app for sharing with people nearby](https://developer.apple.com/documentation/groupactivities/configure-your-app-for-sharing-with-people-nearby)
- [Adding spatial Persona support to an activity](https://developer.apple.com/documentation/groupactivities/adding-spatial-persona-support-to-an-activity)
- [Presenting SharePlay activities from your app's UI](https://developer.apple.com/documentation/groupactivities/promoting-shareplay-activities-from-your-apps-ui)
- [`groupActivityAssociation(_:)`](https://developer.apple.com/documentation/swiftui/view/groupactivityassociation(_:))
- [Human Interface Guidelines — SharePlay](https://developer.apple.com/design/human-interface-guidelines/shareplay)
- [WWDC25 Session 318 — Share visionOS experiences with nearby people](https://developer.apple.com/videos/play/wwdc2025/318)
- [WWDC24 Session 10201 — Customize spatial Persona templates in SharePlay](https://developer.apple.com/videos/play/wwdc2024/10201)
- [WWDC23 Session 10087 — Build spatial SharePlay experiences](https://developer.apple.com/videos/play/wwdc2023/10087)
