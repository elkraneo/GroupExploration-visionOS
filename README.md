# GroupExploration-visionOS

A compiling, unit-tested **starter template** and **AI agent skill** for building **SharePlay (`GroupActivities`) shared immersive experiences** on visionOS 26+ (verified on Xcode 27.3 / visionOS 27.3 SDK, Swift 6.0, zero warnings).

Setting up shared immersive spaces on visionOS involves a maze of subtle interactions—entitlements, Share Window menu donation, multi-window scene races, Swift 6 MainActor isolation traps, `Task.immediate` ordering before `session.join()`, reliable vs. unreliable 3D sync, late-joiner catch-up, custom `SpatialTemplate` spacing rules, and `immersiveSpaceDisplacement` for participant-local HUDs. This repository packages all of those moving parts into one minimal, working baseline you can fork or copy directly into your own app.

> Forked and modernized from [StepIntoVision/GroupExploration](https://github.com/StepIntoVision/GroupExploration) (originally authored by Cristian Díaz).

---

## Quick Start

### Requirements
- **visionOS 26.0+** (built and verified on Xcode 27.3 / visionOS 27.3 SDK, Swift 6.0)
- **Apple Developer account** with the **Group Activities** capability (`com.apple.developer.group-session`)
- **Two physical Apple Vision Pro devices** to test live FaceTime SharePlay or nearby same-room sharing

### Make It Yours
1. Clone the repository and open `GroupExploration.xcodeproj` in Xcode 26/27+.
2. Select the `GroupExploration` target → **Signing & Capabilities**:
   - Select your **Team** (`DEVELOPMENT_TEAM` is intentionally blank in this template).
   - Change **Bundle Identifier** from `com.example.GroupExploration` to your own.
   - Confirm the **Group Activities** capability (`com.apple.developer.group-session`) is enabled.
3. Update `GroupExplorationActivity.activityIdentifier` in [GroupExplorationActivity.swift](GroupExploration/GroupExplorationActivity.swift) to match your bundle identifier prefix.
4. Run the pure-Swift unit tests (no headset required):
   ```sh
   swift test --package-path Packages/SharedSpaceCore
   ```
5. Build and run on Vision Pro hardware. Start SharePlay either from the **Share Window menu** (window bar) or the toolbar **SharePlay** button, then open the **Immersive Space** to tap or grab the shared 3D orb together.

---

## Included Agent Skill

This repository also ships a concise, SDK-verified agent skill at [.agents/skills/visionos-shareplay/SKILL.md](.agents/skills/visionos-shareplay/SKILL.md) covering the visionOS 26/27 SharePlay setup checklist, Swift 6 compiler traps, synchronization decision matrix, and HIG guardrails.

- **In this repo**: automatically discovered by Antigravity, Codex, and Claude Code.
- **In any other visionOS project**: install directly via `skills`:
  ```sh
  npx skills add https://github.com/elkraneo/GroupExploration-visionOS --skill visionos-shareplay
  ```

---

## Architecture & What's Solved

| Area | Files | What It Solves |
|---|---|---|
| **Activity & Share Window Menu Donation** | [GroupExplorationActivity.swift](GroupExploration/GroupExplorationActivity.swift), [ContentView.swift](GroupExploration/ContentView.swift) | Declares `nonisolated struct GroupExplorationActivity: GroupActivity, Transferable, Sendable` (avoiding Swift 6 `@MainActor`-isolated conformance errors) and donates it via `ShareLink` so visionOS starts SharePlay from the Share Window menu instead of falling back to plain window mirroring. |
| **Single-Window + Immersive Scene Routing** | [GroupExplorationApp.swift](GroupExploration/GroupExplorationApp.swift) | Uses visionOS 26's single-instance `Window` (preventing duplicate `WindowGroup` `.sessions()` loops), pairs `handlesExternalEvents(preferring:allowing:)` with `.groupActivityAssociation(.primary("main-window"))`, and runs an idempotent `.task` on `ImmersiveSpace` so closing the main window while immersed never drops incoming sessions. |
| **Race-Free `GroupSession` Lifecycle** | [SharePlayManager.swift](GroupExploration/SharePlayManager.swift) | Guards against actor re-entrancy across `await session.systemCoordinator`, starts all observers with `Task.immediate` **before** `session.join()`, checks `groupSession?.id == session.id` on every task, tears down tasks on `.invalidated` / cancellation, and exposes both **Leave Session** and **End for Everyone**. |
| **Reliable + Unreliable 3D State Sync** | [SharedSceneState.swift](Packages/SharedSpaceCore/Sources/SharedSpaceCore/SharedSceneState.swift), [SharePlayManager.swift](GroupExploration/SharePlayManager.swift) | Monotonic logical clock with deterministic participant tie-breaking (`UpdateStamp`), `.reliable` messaging for taps and final drop commits, throttled (~30 Hz) `.unreliable` messaging during 6DOF `ManipulationComponent` drags, and automatic `.only(newParticipants)` catch-up snapshots for late joiners. |
| **Nearby + FaceTime Participants** | [ParticipantBreakdown.swift](Packages/SharedSpaceCore/Sources/SharedSpaceCore/ParticipantBreakdown.swift), [SharePlayManager.swift](GroupExploration/SharePlayManager.swift) | Separates local vs. remote counts (`Participant.isNearbyWithLocalParticipant`), tracks local spatial Persona state (`localParticipantStates`), and observes remote spatial Personas via visionOS 26 `Observations { coordinator.remoteParticipantStates }`. |
| **Spatial Templates & Roles** | [SpatialTemplates.swift](GroupExploration/SpatialTemplates.swift), [SpatialSeatLayout.swift](Packages/SharedSpaceCore/Sources/SharedSpaceCore/SpatialSeatLayout.swift) | Live switcher for `.sideBySide`, `.surround`, `.conversational`, and a custom 5-seat `ExplorationGalleryTemplate` (unit-tested to enforce `>= 1.0 m` seat spacing and balanced fill order per HIG) with optional `assignRole` / `resignRole`. |
| **Shared 3D Object + Local HUD** | [ImmersiveView.swift](GroupExploration/ImmersiveView.swift) | Interactive orb using `ManipulationComponent.configureEntity(_:)` + `SpatialTapGesture` in the shared coordinate space, paired with a participant-local `ViewAttachmentComponent` HUD anchored via `immersiveSpaceDisplacement.inverse`. |
| **Opt-In Group Immersion Transitions** | [AppModel.swift](GroupExploration/AppModel.swift), [ImmersiveTransitionState.swift](Packages/SharedSpaceCore/Sources/SharedSpaceCore/ImmersiveTransitionState.swift), [ContentView.swift](GroupExploration/ContentView.swift) | Observes `coordinator.groupImmersionStyle` and offers an opt-in banner instead of yanking mid-task users into/out of immersion (per Apple's SharePlay HIG), backed by a deadlock-free 4-state transition machine (`closed`, `opening`, `open`, `dismissing`). |
| **Unit Tests (Swift Testing)** | [SharedSpaceCoreTests.swift](Packages/SharedSpaceCore/Tests/SharedSpaceCoreTests/SharedSpaceCoreTests.swift) | 7 `@Test` cases covering conflict resolution, `Codable` catch-up round-trips, late-joiner diffing, participant breakdowns, immersive transition state recovery, and HIG seat-spacing geometry. |

---

## Swift 6 & Xcode 27 SDK Notes

Every compiler flag in this project (`SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`) is enabled and verified with zero warnings:

- **`nonisolated` `GroupActivity`**: Required under `MainActor` default actor isolation so `GroupActivity` / `Codable` conformances aren't `@MainActor`-isolated when calling `activate()`.
- **`@concurrent` activation**: Matches Apple's visionOS 26/27 sample for invoking `GroupActivity.activate()`.
- **`@preconcurrency import GroupActivities`**: `GroupSession` is still non-`Sendable` in the visionOS 27.3 SDK.
- **`import Combine` in `SharePlayManager.swift`**: `GroupSession.$state` and `$activeParticipants` are still `@Combine.Published` (no Observation/AsyncSequence replacement in SDK 27.3), so `MemberImportVisibility` requires `import Combine` strictly for `.values` bridging.

---

## Project Structure

```
.agents/skills/visionos-shareplay/
└── SKILL.md                           # Portable visionOS 26/27 SharePlay agent skill
GroupExploration/
├── GroupExplorationApp.swift          # Window + ImmersiveSpace scenes & groupActivityAssociation
├── GroupExplorationActivity.swift     # nonisolated GroupActivity + Transferable definition
├── AppModel.swift                     # Single source of truth for immersive transitions & SharePlay
├── SharePlayManager.swift             # GroupSession, SystemCoordinator, Messenger sync & catch-up
├── SpatialTemplates.swift             # System presets + custom SpatialTemplate & roles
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

---

## Extending This Template

- **Real-world shared anchors (same-room Vision Pro)**: Use `WorldAnchor(originFromAnchorTransform: transform, sharedWithNearbyParticipants: true)` and observe `WorldTrackingProvider.worldAnchorSharingAvailability` (remember ARKit does not share world anchors with remote FaceTime peers, so keep `GroupSessionMessenger` for remote sync). For co-located spaces outside FaceTime, use `SharedCoordinateSpaceProvider` with the `com.apple.developer.arkit.shared-coordinate-space.allow` entitlement.
- **Large assets / photos (up to 100 MB)**: Use `GroupSessionJournal` for end-to-end encrypted transfers with automatic late-joiner delivery.
- **Synced video or custom timelines**: Use `AVPlayer.playbackCoordinator.coordinateWithSession(_:)` (with `VideoPlayerComponent` in RealityKit to keep spatial Personas visible) or `AVDelegatingPlaybackCoordinator` for non-AV animations.
- **Tabletop / board games**: Consider `TabletopKit`, which handles SharePlay seat layout, gestures, and state sync out of the box.

---

## Official Apple References

- [Group Activities Framework](https://developer.apple.com/documentation/groupactivities)
- [Implementing SharePlay for immersive spaces in visionOS](https://developer.apple.com/documentation/visionos/implementing-shareplay-for-immersive-spaces-in-visionos)
- [Building a guessing game for visionOS](https://developer.apple.com/documentation/groupactivities/building-a-guessing-game-for-visionos)
- [Configure your visionOS app for sharing with people nearby](https://developer.apple.com/documentation/groupactivities/configure-your-app-for-sharing-with-people-nearby)
- [Adding spatial Persona support to an activity](https://developer.apple.com/documentation/groupactivities/adding-spatial-persona-support-to-an-activity)
- [Presenting SharePlay activities from your app's UI](https://developer.apple.com/documentation/groupactivities/promoting-shareplay-activities-from-your-apps-ui)
- [Synchronizing data during a SharePlay activity](https://developer.apple.com/documentation/groupactivities/synchronizing-data-during-a-shareplay-activity)
- [`groupActivityAssociation(_:)`](https://developer.apple.com/documentation/swiftui/view/groupactivityassociation(_:))
- [`immersiveSpaceDisplacement`](https://developer.apple.com/documentation/swiftui/environmentvalues/immersivespacedisplacement)
- [`ManipulationComponent`](https://developer.apple.com/documentation/realitykit/manipulationcomponent)
- [Human Interface Guidelines — SharePlay](https://developer.apple.com/design/human-interface-guidelines/shareplay)
- [WWDC25 Session 318 — Share visionOS experiences with nearby people](https://developer.apple.com/videos/play/wwdc2025/318)
- [WWDC24 Session 10201 — Customize spatial Persona templates in SharePlay](https://developer.apple.com/videos/play/wwdc2024/10201)
- [Meet with Apple 221 — Build shared experiences for visionOS](https://developer.apple.com/videos/play/meet-with-apple/221)
