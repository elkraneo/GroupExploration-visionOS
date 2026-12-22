//
//  ToggleImmersiveSpaceButton.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import SharedSpaceCore
import SwiftUI

struct ToggleImmersiveSpaceButton: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace

    var body: some View {
        Button {
            Task {
                await appModel.toggleImmersiveSpace(
                    open: openImmersiveSpace,
                    dismiss: dismissImmersiveSpace
                )
            }
        } label: {
            Text(appModel.immersiveState.buttonTitle)
        }
        .disabled(appModel.immersiveState.isTransitioning)
        .fontWeight(.semibold)
    }
}
