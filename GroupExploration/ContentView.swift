//
//  ContentView.swift
//  GroupExploration
//
//  Created by Cristian Díaz on 25.11.25.
//

import GroupActivities
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace

    var body: some View {
        @Bindable var sharePlayManager = appModel.sharePlayManager

        NavigationStack {
            VStack(spacing: 20) {
                SessionStatusView(sharePlayManager: sharePlayManager)

                ToggleImmersiveSpaceButton()
            }
            .padding(32)
            .navigationTitle("Group Exploration")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SharePlayToolbarControl(sharePlayManager: sharePlayManager)
                }
            }
            .alert(
                "SharePlay Error",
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
            // Donates the activity to the visionOS Share Window menu for FaceTime and nearby sharing.
            .background {
                ShareLink(
                    item: GroupExplorationActivity(),
                    preview: SharePreview("Group Exploration")
                )
                .hidden()
            }
            .task {
                await appModel.sharePlayManager.observeGroupSessions { shouldOpenImmersiveSpace in
                    await syncImmersiveSpace(shouldBeOpen: shouldOpenImmersiveSpace)
                }
            }
        }
    }

    private func syncImmersiveSpace(shouldBeOpen: Bool) async {
        if shouldBeOpen, appModel.immersiveSpaceState == .closed {
            appModel.immersiveSpaceState = .inTransition
            switch await openImmersiveSpace(id: appModel.immersiveSpaceID) {
            case .opened:
                break
            case .userCancelled, .error:
                appModel.immersiveSpaceState = .closed
            @unknown default:
                appModel.immersiveSpaceState = .closed
            }
        } else if !shouldBeOpen, appModel.immersiveSpaceState == .open {
            appModel.immersiveSpaceState = .inTransition
            await dismissImmersiveSpace()
        }
    }
}

private struct SessionStatusView: View {
    let sharePlayManager: SharePlayManager

    var body: some View {
        VStack(spacing: 8) {
            Label(statusTitle, systemImage: statusSymbol)
                .font(.headline)

            if sharePlayManager.isSessionActive {
                HStack(spacing: 12) {
                    Text("\(sharePlayManager.activeParticipants.count) active")
                    if sharePlayManager.nearbyParticipantCount > 0 {
                        Text("\(sharePlayManager.nearbyParticipantCount) nearby")
                    }
                    if sharePlayManager.remoteParticipantCount > 0 {
                        Text("\(sharePlayManager.remoteParticipantCount) remote")
                    }
                    if sharePlayManager.isSpatial {
                        Label("Spatial", systemImage: "person.spatialaudio.fill")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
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
                Label("SharePlay", systemImage: "shareplay")
            }
        } else {
            Button {
                Task {
                    await sharePlayManager.startSharePlay()
                }
            } label: {
                Label("SharePlay", systemImage: "shareplay")
            }
        }
    }
}

#Preview(windowStyle: .automatic) {
    ContentView()
        .environment(AppModel())
}
