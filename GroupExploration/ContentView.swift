//
//  ContentView.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import GroupActivities
import SharedSpaceCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace

    var body: some View {
        @Bindable var sharePlayManager = appModel.sharePlayManager

        NavigationStack {
            VStack(spacing: 20) {
                SessionStatusCard(sharePlayManager: sharePlayManager)

                if let requestedOpen = sharePlayManager.groupImmersiveSpaceRequested,
                   requestedOpen != appModel.immersiveState.isOpenOrOpening {
                    GroupImmersionOptInBanner(
                        groupOpenedSpace: requestedOpen,
                        onAccept: {
                            sharePlayManager.clearGroupImmersionPrompt()
                            Task {
                                if requestedOpen {
                                    await appModel.openImmersiveSpace(using: openImmersiveSpace)
                                } else {
                                    await appModel.dismissImmersiveSpace(using: dismissImmersiveSpace)
                                }
                            }
                        },
                        onDismiss: {
                            sharePlayManager.clearGroupImmersionPrompt()
                        }
                    )
                }

                if sharePlayManager.isSessionActive {
                    SpatialTemplateControls(sharePlayManager: sharePlayManager)
                }

                VStack(spacing: 12) {
                    ToggleImmersiveSpaceButton()

                    Button {
                        sharePlayManager.cycleOrbColor()
                    } label: {
                        Label(
                            "Shared Orb: \(sharePlayManager.sharedObject.color.displayName)",
                            systemImage: "circle.fill"
                        )
                    }
                    .tint(sharePlayManager.sharedObject.color.swiftUIColor)
                }
            }
            .padding(28)
            .frame(minWidth: 360)
            .navigationTitle("Group Exploration")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SharePlayToolbarControl(sharePlayManager: sharePlayManager)
                }
            }
            .alert(
                "SharePlay Unavailable",
                isPresented: $sharePlayManager.isPresentingError,
                actions: {
                    Button("OK", role: .cancel) {}
                },
                message: {
                    if let message = sharePlayManager.lastErrorMessage {
                        Text(message)
                    }
                }
            )
            // Keeps the activity donated to the visionOS Share Window menu even
            // when the toolbar swaps to the active session Menu.
            .background {
                ShareLink(
                    item: GroupExplorationActivity(),
                    preview: SharePreview("Group Exploration")
                )
                .hidden()
            }
            .task {
                await appModel.sharePlayManager.observeGroupSessions()
            }
        }
    }
}

// MARK: - Subviews

private struct SessionStatusCard: View {
    let sharePlayManager: SharePlayManager

    var body: some View {
        VStack(spacing: 8) {
            Label(statusTitle, systemImage: statusSymbol)
                .font(.headline)

            if sharePlayManager.isSessionActive {
                Text(participantSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if sharePlayManager.isSpatial || sharePlayManager.remoteSpatialCount > 0 {
                    Label("Spatial Persona Active", systemImage: "person.2.wave.2")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Start from the Share Window menu or toolbar to invite nearby or FaceTime participants.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var statusTitle: String {
        switch sharePlayManager.sessionState {
        case .idle:
            String(localized: "Not Sharing")
        case .waiting:
            String(localized: "Connecting to SharePlay…")
        case .joined:
            String(localized: "SharePlay Active")
        }
    }

    private var statusSymbol: String {
        switch sharePlayManager.sessionState {
        case .idle:
            "shareplay.slash"
        case .waiting, .joined:
            "shareplay"
        }
    }

    private var participantSummary: String {
        let p = sharePlayManager.participants
        if p.otherParticipantsCount == 0 {
            return String(localized: "Waiting for others to join")
        }

        var parts: [String] = []
        if p.nearbyOthersCount > 0 {
            parts.append(String(localized: "\(p.nearbyOthersCount) nearby"))
        }
        if p.remoteOthersCount > 0 {
            parts.append(String(localized: "\(p.remoteOthersCount) on FaceTime"))
        }
        let breakdown = parts.formatted(.list(type: .and))
        return String(localized: "You and \(p.otherParticipantsCount) others (\(breakdown))")
    }
}

private struct GroupImmersionOptInBanner: View {
    let groupOpenedSpace: Bool
    let onAccept: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text(
                groupOpenedSpace
                    ? "Your group opened the Immersive Space."
                    : "Your group left the Immersive Space."
            )
            .font(.subheadline)
            .multilineTextAlignment(.center)

            ViewThatFits {
                HStack(spacing: 12) {
                    bannerButtons
                }
                VStack(spacing: 8) {
                    bannerButtons
                }
            }
        }
        .padding(14)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
    }

    @ViewBuilder
    private var bannerButtons: some View {
        Button(groupOpenedSpace ? "Join Space" : "Leave Space", action: onAccept)
            .buttonStyle(.borderedProminent)
        Button("Not Now", role: .cancel, action: onDismiss)
            .buttonStyle(.bordered)
    }
}

private struct SpatialTemplateControls: View {
    let sharePlayManager: SharePlayManager

    var body: some View {
        @Bindable var manager = sharePlayManager

        VStack(spacing: 10) {
            Picker("Spatial Template", selection: $manager.selectedTemplate) {
                ForEach(TemplatePreset.allCases) { preset in
                    Text(preset.title).tag(preset)
                }
            }
            .pickerStyle(.segmented)

            if manager.selectedTemplate == .customGallery {
                Button(manager.isPresenter ? "Step Down as Presenter" : "Move to Presenter Spot") {
                    manager.togglePresenterRole()
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

private struct SharePlayToolbarControl: View {
    let sharePlayManager: SharePlayManager

    var body: some View {
        if sharePlayManager.isSessionActive {
            Menu {
                Button("Leave Session") {
                    sharePlayManager.leaveSession()
                }
                Button("End for Everyone", role: .destructive) {
                    sharePlayManager.endSession()
                }
            } label: {
                Label("Manage SharePlay", systemImage: "shareplay")
            }
        } else {
            ShareLink(
                item: GroupExplorationActivity(),
                preview: SharePreview("Group Exploration")
            ) {
                Label("Start SharePlay", systemImage: "shareplay")
            }
        }
    }
}

extension SharedColor {
    var swiftUIColor: Color {
        switch self {
        case .cyan: .cyan
        case .indigo: .indigo
        case .mint: .mint
        case .orange: .orange
        case .pink: .pink
        }
    }

    var uiColor: UIColor {
        switch self {
        case .cyan: .systemCyan
        case .indigo: .systemIndigo
        case .mint: .systemMint
        case .orange: .systemOrange
        case .pink: .systemPink
        }
    }
}

#Preview(windowStyle: .automatic) {
    ContentView()
        .environment(AppModel())
}
