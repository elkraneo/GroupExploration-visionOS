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
/// Key setup points for visionOS 26/27 + Swift 6 (`MainActor` default isolation):
/// - `nonisolated struct` avoids `@MainActor`-isolated `GroupActivity` / `Codable` conformances.
/// - Conforming to `Transferable` provides the default `GroupActivityTransferRepresentation`,
///   enabling `ShareLink` and donating the activity to the visionOS Share Window menu.
/// - Replace `activityIdentifier` with your own reverse-DNS bundle identifier prefix.
nonisolated struct GroupExplorationActivity: GroupActivity, Transferable, Sendable {
    static let activityIdentifier = "com.example.GroupExploration.explore"

    var metadata: GroupActivityMetadata {
        var metadata = GroupActivityMetadata()
        metadata.title = String(localized: "Group Exploration")
        metadata.subtitle = String(localized: "Explore and manipulate shared 3D objects together")
        metadata.type = .exploreTogether
        metadata.sceneAssociationBehavior = .default
        return metadata
    }
}
