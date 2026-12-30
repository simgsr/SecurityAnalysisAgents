import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.destination) {
                Section("Workspace") {
                    ForEach(Destination.allCases) { destination in
                        Label(destination.rawValue, systemImage: destination.icon)
                            .tag(destination)
                    }
                }
                Section("Python Engine") {
                    EngineStatusLine()
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
        } detail: {
            switch model.destination {
            case .analysis:
                AnalysisView()
            case .research:
                ResearchView()
            case .providers:
                ProvidersView()
            case .run:
                RunView()
            }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 900, minHeight: 620)
        .task { await model.bootstrap() }
        .sheet(isPresented: attentionBinding) {
            announcementSheet
        }
        .alert(item: $model.confirmation) { action in
            switch action {
            case .clearCheckpoints:
                return Alert(
                    title: Text("Clear all checkpoints?"),
                    message: Text("This removes saved checkpoint state for every ticker. Memory logs and saved reports are not deleted."),
                    primaryButton: .destructive(Text("Clear Checkpoints")) {
                        Task { await model.perform(action) }
                    },
                    secondaryButton: .cancel()
                )
            case .resetSettings:
                return Alert(
                    title: Text("Reset settings to defaults?"),
                    message: Text("This resets the analysis form, provider preferences and model choices. API keys in Keychain are kept."),
                    primaryButton: .destructive(Text("Reset Settings")) {
                        Task { await model.perform(action) }
                    },
                    secondaryButton: .cancel()
                )
            }
        }
    }

    private var attentionBinding: Binding<Bool> {
        Binding(
            get: { model.announcementsNeedAttention && !model.announcementAcknowledged },
            set: { isPresented in
                if !isPresented {
                    model.announcementAcknowledged = true
                }
            }
        )
    }

    private var announcementSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Announcements", systemImage: "megaphone")
                .font(.title2.weight(.semibold))
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.announcements, id: \.self) { announcement in
                        Text(announcement)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Continue") {
                    model.announcementAcknowledged = true
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(minWidth: 460, minHeight: 230)
        .interactiveDismissDisabled()
    }
}
