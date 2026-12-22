//
//  SpatialTemplates.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import GroupActivities
import SharedSpaceCore

/// Preset spatial Persona arrangements selectable during a SharePlay session.
enum TemplatePreset: String, CaseIterable, Identifiable, Equatable, Sendable {
    case sideBySide
    case surround
    case conversational
    case customGallery

    var id: Self { self }

    var title: String {
        switch self {
        case .sideBySide: "Side by Side"
        case .surround: "Surround"
        case .conversational: "Conversational"
        case .customGallery: "Custom Gallery"
        }
    }

    var preference: SpatialTemplatePreference {
        switch self {
        case .sideBySide:
            .sideBySide
        case .surround:
            .surround
        case .conversational:
            .conversational
        case .customGallery:
            .custom(ExplorationGalleryTemplate())
        }
    }
}

/// Optional role for the custom gallery template (kept independent of seat availability per HIG).
enum ExplorationRole: String, SpatialTemplateRole {
    case presenter
}

/// Custom 5-seat spatial template whose geometry is unit-tested in `SharedSpaceCore`
/// to maintain >= 1.0m spacing and balanced fill order.
struct ExplorationGalleryTemplate: SpatialTemplate {
    let configuration = SpatialTemplateConfiguration(defaultInitiatorRole: nil)

    var elements: [any SpatialTemplateElement] {
        SpatialSeatSpec.gallerySeats.map { spec in
            let role: (any SpatialTemplateRole)? = spec.role == .presenter ? ExplorationRole.presenter : nil
            return SpatialTemplateSeatElement(
                position: .app.offsetBy(x: spec.x, z: spec.z),
                direction: .lookingAt(.app),
                role: role
            )
        }
    }
}
