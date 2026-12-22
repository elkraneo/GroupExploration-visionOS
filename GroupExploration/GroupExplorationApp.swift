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
        WindowGroup {
            ContentView()
                .environment(appModel)
                .handlesExternalEvents(
                    preferring: [GroupExplorationActivity.activityIdentifier],
                    allowing: [GroupExplorationActivity.activityIdentifier]
                )
                .groupActivityAssociation(.primary("main-window"))
        }
        .windowResizability(.contentSize)

        ImmersiveSpace(id: appModel.immersiveSpaceID) {
            ImmersiveView()
                .environment(appModel)
                .onAppear {
                    appModel.immersiveSpaceState = .open
                }
                .onDisappear {
                    appModel.immersiveSpaceState = .closed
                }
                .handlesExternalEvents(
                    preferring: [],
                    allowing: [GroupExplorationActivity.activityIdentifier]
                )
        }
        .immersionStyle(selection: .constant(.progressive), in: .progressive)
    }
}
