//
//  AppModel.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import SharedSpaceCore
import SwiftUI

/// Single source of truth for scene identifiers, immersive space transitions,
/// and the SharePlay session manager.
@MainActor
@Observable
final class AppModel {
    let mainWindowID = "main-window"
    let immersiveSpaceID = "ImmersiveSpace"

    private(set) var immersiveState: ImmersiveTransitionState = .closed
    let sharePlayManager = SharePlayManager()

    func openImmersiveSpace(using action: OpenImmersiveSpaceAction) async {
        guard immersiveState.beginOpening() else { return }
        switch await action(id: immersiveSpaceID) {
        case .opened:
            immersiveState.finishOpening(succeeded: true)
        case .userCancelled, .error:
            immersiveState.finishOpening(succeeded: false)
        @unknown default:
            immersiveState.finishOpening(succeeded: false)
        }
    }

    func dismissImmersiveSpace(using action: DismissImmersiveSpaceAction) async {
        guard immersiveState.beginDismissing() else { return }
        await action()
        // Explicitly settle `.closed` after `dismissImmersiveSpace()` returns so
        // the state machine can never wedge in `.dismissing` if `onDisappear` raced
        // with a Digital Crown dismissal.
        immersiveState.finishDismissing()
    }

    func toggleImmersiveSpace(
        open: OpenImmersiveSpaceAction,
        dismiss: DismissImmersiveSpaceAction
    ) async {
        switch immersiveState {
        case .closed:
            await openImmersiveSpace(using: open)
        case .open:
            await dismissImmersiveSpace(using: dismiss)
        case .opening, .dismissing:
            break
        }
    }

    func immersiveSpaceDidAppear() {
        immersiveState.didAppear()
    }

    func immersiveSpaceDidDisappear() {
        immersiveState.didDisappear()
    }
}
