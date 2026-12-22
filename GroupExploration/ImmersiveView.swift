//
//  ImmersiveView.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import OSLog
import RealityKit
import RealityKitContent
import SwiftUI

struct ImmersiveView: View {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.reality2713.GroupExploration",
        category: "ImmersiveView"
    )

    var body: some View {
        RealityView { content in
            do {
                let immersiveContentEntity = try await Entity(
                    named: "Immersive",
                    in: realityKitContentBundle
                )
                content.add(immersiveContentEntity)
            } catch {
                Self.logger.error("Failed to load Immersive scene: \(error.localizedDescription)")
            }
        }
    }
}

#Preview(immersionStyle: .progressive) {
    ImmersiveView()
        .environment(AppModel())
}
