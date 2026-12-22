//
//  GroupExplorationApp.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import GroupActivities
import SwiftUI

@main
struct GroupExplorationApp: App {
    @State private var appModel = AppModel()

    var body: some Scene {
        // Single-instance `Window` (visionOS 26+) prevents duplicate `sessions()`
        // observers and conflicting `.groupActivityAssociation(.primary(...))` claims.
        Window("Group Exploration", id: appModel.mainWindowID) {
            ContentView()
                .environment(appModel)
                .handlesExternalEvents(
                    preferring: [GroupExplorationActivity.activityIdentifier],
                    allowing: [GroupExplorationActivity.activityIdentifier]
                )
                .groupActivityAssociation(.primary(appModel.mainWindowID))
        }
        .windowResizability(.contentSize)

        ImmersiveSpace(id: appModel.immersiveSpaceID) {
            ImmersiveView()
                .environment(appModel)
                .onAppear {
                    appModel.immersiveSpaceDidAppear()
                }
                .onDisappear {
                    appModel.immersiveSpaceDidDisappear()
                }
                .handlesExternalEvents(
                    preferring: [],
                    allowing: [GroupExplorationActivity.activityIdentifier]
                )
                // Idempotent session observer ensures incoming SharePlay sessions are
                // still received even if the user closed the main window while immersed.
                .task {
                    await appModel.sharePlayManager.observeGroupSessions()
                }
        }
        .immersionStyle(selection: .constant(.progressive), in: .progressive)
    }
}
