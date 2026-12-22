//
//  GroupExplorationActivity.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import CoreTransferable
import Foundation
import GroupActivities

/// SharePlay activity for exploring an immersive space together on visionOS.
///
/// Conforming to `Transferable` enables `ShareLink` presentation and donates the
/// activity to the visionOS Share Window menu for both FaceTime and nearby sharing.
nonisolated struct GroupExplorationActivity: GroupActivity, Transferable, Sendable {
    static let activityIdentifier = "com.reality2713.GroupExploration.explore"

    var metadata: GroupActivityMetadata {
        var metadata = GroupActivityMetadata()
        metadata.title = String(localized: "Group Exploration")
        metadata.subtitle = String(localized: "Explore immersive spaces together")
        metadata.type = .exploreTogether
        metadata.sceneAssociationBehavior = .default
        return metadata
    }
}
