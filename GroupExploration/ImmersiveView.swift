//
//  ImmersiveView.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import OSLog
import RealityKit
import RealityKitContent
import SharedSpaceCore
import Spatial
import SwiftUI

struct ImmersiveView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    @Environment(\.immersiveSpaceDisplacement) private var immersiveSpaceDisplacement

    @State private var sharedOrbEntity: ModelEntity?
    @State private var localHUDAnchorEntity: Entity?
    @State private var subscriptions: [EventSubscription] = []
    @State private var isLocallyManipulating = false
    @State private var loadErrorMessage: String?

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.example.GroupExploration",
        category: "ImmersiveView"
    )

    var body: some View {
        RealityView { content in
            do {
                let sceneEntity = try await Entity(
                    named: "Immersive",
                    in: realityKitContentBundle
                )
                content.add(sceneEntity)
            } catch {
                Self.logger.error("Failed to load Immersive scene: \(error.localizedDescription)")
                loadErrorMessage = error.localizedDescription
            }

            // Shared 3D interactive orb in the group's shared coordinate space.
            let orb = makeSharedOrb(for: appModel.sharePlayManager.sharedObject)
            ManipulationComponent.configureEntity(orb)
            content.add(orb)
            sharedOrbEntity = orb

            // Sync ManipulationComponent gestures across participants:
            // unreliable delivery during drag, reliable commit on release.
            let willBegin = content.subscribe(to: ManipulationEvents.WillBegin.self, on: orb) { _ in
                isLocallyManipulating = true
            }
            let didUpdate = content.subscribe(to: ManipulationEvents.DidUpdateTransform.self, on: orb) { event in
                let transform = event.entity.transform
                appModel.sharePlayManager.syncOrbTransform(
                    PoseSnapshot(position: transform.translation, orientation: transform.rotation),
                    isFinal: false
                )
            }
            let willEnd = content.subscribe(to: ManipulationEvents.WillEnd.self, on: orb) { event in
                isLocallyManipulating = false
                let transform = event.entity.transform
                appModel.sharePlayManager.syncOrbTransform(
                    PoseSnapshot(position: transform.translation, orientation: transform.rotation),
                    isFinal: true
                )
            }
            subscriptions = [willBegin, didUpdate, willEnd]

            // Participant-local HUD anchored via inverse `immersiveSpaceDisplacement`
            // so each person has private controls in front of their own position.
            let hudAnchor = Entity()
            hudAnchor.name = "LocalHUDAnchor"

            let hudPanel = Entity()
            hudPanel.position = SIMD3<Float>(0, 1.1, -1.15)
            hudPanel.components.set(
                ViewAttachmentComponent(
                    rootView: LocalImmersiveHUD(
                        appModel: appModel,
                        loadErrorMessage: loadErrorMessage,
                        onExit: {
                            Task {
                                await appModel.dismissImmersiveSpace(using: dismissImmersiveSpace)
                            }
                        }
                    )
                )
            )
            hudAnchor.addChild(hudPanel)
            hudAnchor.transform = Self.inverseTransform(for: immersiveSpaceDisplacement)
            content.add(hudAnchor)
            localHUDAnchorEntity = hudAnchor
        } update: { _ in
            let objectState = appModel.sharePlayManager.sharedObject

            if let orb = sharedOrbEntity {
                orb.model?.materials = [Self.orbMaterial(for: objectState.color)]
                if !isLocallyManipulating {
                    orb.position = objectState.pose.position
                    orb.orientation = objectState.pose.orientation
                }
            }

            if let hudAnchor = localHUDAnchorEntity {
                hudAnchor.transform = Self.inverseTransform(for: immersiveSpaceDisplacement)
            }
        }
        .gesture(
            SpatialTapGesture()
                .targetedToAnyEntity()
                .onEnded { value in
                    if value.entity == sharedOrbEntity {
                        appModel.sharePlayManager.cycleOrbColor()
                    }
                }
        )
    }

    private func makeSharedOrb(for state: SharedObjectState) -> ModelEntity {
        let mesh = MeshResource.generateSphere(radius: 0.14)
        let entity = ModelEntity(mesh: mesh, materials: [Self.orbMaterial(for: state.color)])
        entity.name = "SharedExplorationOrb"
        entity.position = state.pose.position
        entity.orientation = state.pose.orientation
        return entity
    }

    private static func orbMaterial(for color: SharedColor) -> SimpleMaterial {
        SimpleMaterial(color: color.uiColor, roughness: 0.2, isMetallic: true)
    }

    private static func inverseTransform(for displacement: Pose3D) -> Transform {
        let inverse = displacement.inverse
        let translation = SIMD3<Float>(
            Float(inverse.position.x),
            Float(inverse.position.y),
            Float(inverse.position.z)
        )
        let q = inverse.rotation.quaternion
        let rotation = simd_quatf(
            ix: Float(q.imag.x),
            iy: Float(q.imag.y),
            iz: Float(q.imag.z),
            r: Float(q.real)
        )
        return Transform(scale: .one, rotation: rotation, translation: translation)
    }
}

private struct LocalImmersiveHUD: View {
    let appModel: AppModel
    let loadErrorMessage: String?
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if let loadErrorMessage {
                Label("Scene load error: \(loadErrorMessage)", systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Text("Tap or grab the orb to sync across participants")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button {
                    appModel.sharePlayManager.cycleOrbColor()
                } label: {
                    Label("Change Color", systemImage: "paintpalette")
                }
                .buttonStyle(.bordered)

                Button(role: .destructive, action: onExit) {
                    Label("Exit Space", systemImage: "xmark.circle")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .glassBackgroundEffect()
    }
}

#Preview(immersionStyle: .progressive) {
    ImmersiveView()
        .environment(AppModel())
}
